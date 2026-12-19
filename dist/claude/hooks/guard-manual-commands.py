#!/usr/bin/env python3
"""Check Bash tool calls for browser runners and direct runs of project checks."""

from __future__ import annotations

from dataclasses import dataclass, field, replace
import json
import os
import re
import shlex
import subprocess
import sys
from typing import Generator, Iterator, TextIO


# These tools skip the registry lookup, so registered checks such as git diff --check go through.
EVERYDAY_TOOLS = frozenset(
	"cd pushd popd : true false pwd echo printf test [ export unset read "
	"cat head tail cut sort uniq tr sed awk grep rg find ls du df file stat git "
	"mkdir cp mv trash chmod touch date basename dirname sleep which type agent-run".split()
)
# Runners blocked by name even without a project registry.
BROWSERS = frozenset(("playwright", "cypress"))
# These tools should run through agent-run in projects with registrations.
CHECK_TOOLS = frozenset("vitest jest eslint prettier oxlint oxfmt ruff pytest mypy tsc".split())
# Options whose next word belongs to the wrapper, even if it names a check tool.
WRAPPER_VALUE_OPTIONS = {
	"bun": (),
	"bunx": ("-p", "--package"),
	"npm": ("--package",),
	"npx": ("-p", "--package"),
	"pnpm": ("--package", "--filter", "-F", "--dir", "-C"),
	"uv": ("--with", "--with-editable", "--with-requirements", "--project", "--directory"),
	"uvx": ("--from", "--with", "--with-editable", "--with-requirements", "--python", "-p"),
	"yarn": ("--cwd",),
}
# Wrapper subcommands that run the tool named after them.
RUN_SUBCOMMANDS = frozenset((
	("bun", "run"), ("bun", "x"), ("npm", "exec"), ("pnpm", "dlx"), ("pnpm", "exec"),
	("uv", "run"), ("yarn", "dlx"), ("yarn", "exec"), ("yarn", "run"),
))
# Shell prefixes before the executable.
BUILTIN_PREFIXES = frozenset(("command", "exec"))
# Names permitted in leading shell assignments.
ASSIGNMENT = re.compile(r"[a-zA-Z_]\w*=", re.ASCII)
# Separate shell syntax at token boundaries. Arithmetic shifts stay inside their word.
TOKEN = re.compile(
	r"""(?P<space>[ \t]+|\\\n)|(?P<comment>\#[^\n]*)|
		(?P<substitution>\$\((?!\()|[<>]\()|(?P<redirect>&>>?|[0-9]*(?:<<<|<<-?|[<>]&|<>|>>|>\||[<>]))|
		(?P<separator>\n|&&|\|\||\|&|[;&|])|(?P<group>[()])|
		(?P<word>(?:\$\(\((?:[^()]|\([^()]*\))*\)\)|
			'[^']*'|"(?:[^"\\]|\\[\s\S])*"|\\[\s\S]|(?!\$\()[^ \t\n'"\\<>()&;|])+)
	""",
	re.VERBOSE,
)


@dataclass(frozen=True)
class Command:
	"""Keep decoded words for matching and original words for the suggested command."""

	# The arguments with shell quoting removed.
	words: tuple[str, ...]
	# The same arguments as written in the request.
	raw: tuple[str, ...]
	# The index of the executable after assignments and shell prefixes.
	program: int
	# The operator that follows the command.
	separator: str
	# Whether all arguments and input can be preserved in a suggestion.
	replaceable: bool
	# Whether this command runs inside parentheses.
	grouped: bool = False
	# Whether the shell tokens could be read without guessing.
	parsed: bool = True
	# Whether the command was found in text supplied through a heredoc.
	heredoc_body: bool = False
	# The source offsets at the end of each word in a replaceable command.
	word_ends: tuple[int, ...] = ()

	@property
	def argv(self) -> tuple[str, ...]:
		"""Return the executable and arguments used to look up a registration."""
		return self.words[self.program:]

	@property
	def name(self) -> str:
		"""Return the executable name for checks that also accept an absolute path."""
		return os.path.basename(self.words[self.program]) if self.argv else ""


@dataclass(frozen=True)
class Payload:
	"""Keep the command and its session directory from the hook runner."""

	# The original command line.
	source: str
	# The folder in which the outer shell starts.
	cwd: str


@dataclass(frozen=True)
class RegistryLocation:
	"""Keep the lookup folder and the information needed for replacements."""

	# The folder from which agent-run should find the project.
	directory: str
	# Whether the command line could run a check from a different folder.
	folder_uncertain: bool = False


class _ParseError(ValueError):
	"""Mark shell text that needs the fallback checks."""


@dataclass
class _CommandBuilder:
	"""Collect the words and redirections up to one shell boundary."""

	# The start used when falling back to a plain split.
	start: int = 0
	# Whether the complete command can be reproduced by a suggestion.
	replaceable: bool = True
	# The current word, which may continue after a substitution.
	spelling: str = ""
	# Decoded words used to match registered commands.
	words: list[str] = field(default_factory=list)
	# Original words used to preserve quoting in suggestions.
	raw: list[str] = field(default_factory=list)
	# The source offsets at the end of the collected words.
	word_ends: list[int] = field(default_factory=list)
	# The operator whose target is still pending.
	redirect: str = ""
	# The delimiters for heredocs owned by this command.
	delimiters: list[tuple[str, bool]] = field(default_factory=list)

	def add_word(self, end: int) -> None:
		"""Keep an argument or heredoc delimiter and drop ordinary redirect targets.

		Args:
			end: The source offset just after the word.
		"""
		# The assembled word, including any suffix after a substitution.
		spelling = self.spelling
		self.spelling = ""
		if not spelling or spelling in ("{", "}"):
			return

		# The same word with its shell quoting removed.
		try:
			word = decode_word(spelling)
		except ValueError as error:
			raise _ParseError from error
		if self.redirect in ("<<", "<<-"):
			self.delimiters.append((word, self.redirect == "<<-"))
		if not self.redirect:
			self.words.append(word)
			self.raw.append(spelling)
			self.word_ends.append(end)
		self.redirect = ""

	def finish(self, boundary: str, grouped: bool) -> Command:
		"""Return the collected command with its boundary and replacement eligibility.

		Args:
			boundary: The token ending the command.
			grouped: Whether the command was inside parentheses.

		Returns:
			The completed command, which may have no program.
		"""
		if self.redirect:
			raise _ParseError

		return Command(tuple(self.words), tuple(self.raw), find_program(self.words),
					   boundary, self.replaceable, grouped, word_ends=tuple(self.word_ends))


@dataclass(frozen=True)
class RegistrationMatch:
	"""Keep the registry fields needed to refuse a call or suggest a replacement."""

	# The command that starts with the registration's arguments.
	command: Command
	# The number of arguments covered by the registration.
	count: int
	# The name to pass to agent-run.
	name: str
	# Whether a person must run the command.
	manual: bool
	# Whether the registration takes repeated file flags.
	file_list: bool
	# The check's working directory relative to the project root.
	directory: str


def main() -> int:
	"""Refuse browser runners, manual-only runs and direct calls to project checks."""
	payload = read_payload(sys.stdin)
	if payload is None:
		return 0

	# The source and folder used in the manual refusal.
	source, cwd = payload.source, payload.cwd
	# The commands shared by the browser and registry checks.
	commands = list(parse_commands(source))
	for command in commands:
		# The tool started directly or through a wrapper.
		tool = unwrap_package_manager(command)
		# uvx runs Python tools, so only the check tool rule looks through it.
		runner = os.path.basename(tool[0]) if tool and command.name != "uvx" else ""
		if runner in BROWSERS:
			return refuse(f"raw {runner} command", source, cwd)

	# Programs that warrant looking up a registration.
	candidates = [command for command in commands if command.name and command.name not in EVERYDAY_TOOLS]
	if not candidates:
		return 0

	# The lookup location depends on directory changes in the outer shell.
	location = registry_location([command for command in commands if not command.heredoc_body], cwd)
	try:
		# One registry response for the entire tool call.
		registrations = read_registrations(location.directory)
		if not registrations:
			return 0

		# The Git root is only needed for a replacement in a known folder.
		root = ""
		if not location.folder_uncertain:
			root = run_tool(location.directory, "git", "rev-parse", "--show-toplevel").rstrip("\n")
	except subprocess.TimeoutExpired:
		return 0

	# The first eligible registration, with manual matches taking priority.
	match = find_registration(candidates, registrations, location.directory, root)
	if match:
		if match.manual:
			return refuse("manual-only command", source, cwd)
		return refuse("direct registered command", source, cwd,
					  replace_invocation(source, match.command, replacement_command(match)))

	if not location.folder_uncertain:
		for command in candidates:
			if command.replaceable and runs_check_tool(command):
				return refuse_check_tool(source, command, registrations)
	return 0


def read_payload(stream: TextIO) -> Payload | None:
	"""Return a Bash command and its session folder from a valid hook payload.

	Args:
		stream: The JSON input from the hook runner.

	Returns:
		The command and folder, or None when the call does not need checking.
	"""
	try:
		# The raw fields supplied to the hook.
		payload = json.load(stream)
		if payload["tool_name"] != "Bash":
			return None

		# Shell source to check.
		source = payload["tool_input"]["command"]
		# The session folder, falling back to the current directory.
		cwd = payload.get("cwd") or os.getcwd()
		if isinstance(source, str) and source and isinstance(cwd, str) and "\0" not in cwd + source:
			return Payload(source, cwd)
	except (KeyError, OSError, TypeError, ValueError, RecursionError):
		pass
	return None


def parse_commands(source: str) -> Iterator[Command]:
	"""Yield simple commands and any commands found in heredoc text.

	Args:
		source: The original shell text.

	Yields:
		Commands with enough context to decide whether a replacement can preserve input.
	"""
	# The current offset, including any heredoc bodies already read.
	position = 0
	# The command that owns subsequent words and redirections.
	builder = _CommandBuilder()
	# Each parenthesis has its own command builder until the closing token.
	outer_builders: list[_CommandBuilder] = []
	# Heredoc bodies start at the next newline, after all commands on the header line.
	pending: list[tuple[str, bool]] = []
	try:
		while position < len(source) or builder.spelling or builder.words or builder.redirect:
			# One token at a time so the loop can skip verbatim heredoc bodies.
			kind, spelling = read_token(source, position)
			position += len(spelling)
			if kind == "word":
				builder.spelling += spelling
				continue
			if kind == "substitution":
				# Keep the word open for a suffix, using a placeholder for the unknown output.
				builder.spelling += "$()"
				outer_builders.append(builder)
				builder = _CommandBuilder(start=position)
				continue

			builder.add_word(position - len(spelling))
			if kind == "redirect":
				builder.redirect = spelling.lstrip("0123456789")
				builder.replaceable &= not builder.redirect.startswith("<")
			elif kind in ("separator", "group"):
				# A pipe can cross a newline or parenthesis before reaching its first command.
				supplied_input = not builder.replaceable and not builder.words
				# Finish before updating the parenthesis stack so cd keeps its scope.
				command = builder.finish(spelling, bool(outer_builders))
				if builder.words:
					yield command
				pending.extend(builder.delimiters)

				if spelling == "\n":
					position = yield from read_heredoc_commands(source, position, pending)
					pending.clear()

				if spelling == ")" and outer_builders:
					builder = outer_builders.pop()
					if builder.spelling:
						builder.replaceable = False
					continue
				if spelling == "(":
					outer_builders.append(_CommandBuilder(start=position))

				builder = _CommandBuilder(
					start=position, replaceable=not (supplied_input or spelling in ("|", "|&")),
				)
	except _ParseError:
		# An inner error can also leave part of the outer command unchecked.
		yield from fallback_commands(source[(outer_builders[0] if outer_builders else builder).start:])


def read_heredoc_commands(
	source: str, position: int, delimiters: list[tuple[str, bool]],
) -> Generator[Command, None, int]:
	"""Check heredoc bodies for commands, whatever program receives them.

	Args:
		source: The shell text containing the heredocs.
		position: The start of the first body.
		delimiters: Closing markers and whether each marker allows leading tabs.

	Yields:
		Commands found in the bodies, whatever program receives them.

	Returns:
		The offset after the last body.
	"""
	for delimiter, strip_tabs in delimiters:
		# The body starts where the header or previous heredoc ended.
		body, position = read_heredoc(source, position, delimiter, strip_tabs)
		# Keep quotes across lines so commands between quoted strings are checked.
		for command in parse_commands(body):
			yield replace(command, replaceable=False, heredoc_body=True)

	return position


def read_token(source: str, position: int) -> tuple[str, str]:
	"""Read one token or an end-of-input boundary to finish the final command.

	Args:
		source: The shell command line.
		position: The next character to tokenise.

	Returns:
		The token kind and its original spelling.

	Raises:
		_ParseError: The next character cannot start a supported token.
	"""
	if position == len(source):
		return "separator", ""

	# The next complete token at this position.
	token = TOKEN.match(source, position)
	if token is None:
		raise _ParseError
	return token.lastgroup, token[0]


def decode_word(spelling: str) -> str:
	"""Remove quoting from one shell word.

	Args:
		spelling: The original token, including any quotes.

	Returns:
		The literal word without shell expansion.
	"""
	# Remove quotes and escapes from the word. Keep whitespace and hashes because
	# the token reader has already identified the word's boundaries.
	lexer = shlex.shlex(spelling, posix=True)
	lexer.commenters = lexer.whitespace = ""
	lexer.whitespace_split = True
	return next(iter(lexer), "")


def read_heredoc(source: str, start: int, delimiter: str, strip_tabs: bool) -> tuple[str, int]:
	"""Read one heredoc body and skip its closing marker.

	Args:
		source: The command text containing the heredoc.
		start: The position after the command line or previous delimiter.
		delimiter: The unquoted marker that ends the body.
		strip_tabs: Whether the shell removes leading tabs before matching the marker.

	Returns:
		The body and the position of the next shell text.
	"""
	# The next line to compare with the delimiter.
	position = start
	while position < len(source):
		# The newline after the current heredoc line, if present.
		end = source.find("\n", position)
		if end < 0:
			end = len(source)

		# The line to compare with the closing marker.
		line = source[position:end]
		if (line.lstrip("\t") if strip_tabs else line) == delimiter:
			return source[start:position], min(end + 1, len(source))
		position = end + 1

	return source[start:], len(source)


def fallback_commands(source: str) -> Iterator[Command]:
	"""Keep browser and manual-only checks available after a tokenisation error.

	Args:
		source: The shell text from the start of the command that failed to parse.

	Yields:
		Approximate commands that cannot be used to build a replacement.
	"""
	for segment in re.split(r"[;&|\n]", source):
		# Approximate words for the checks that can still refuse the command.
		words = tuple(word.strip("'\"(){}") for word in segment.split())
		yield Command(words, words, find_program(words), "", False, parsed=False)


def find_program(words: list[str] | tuple[str, ...]) -> int:
	"""Skip assignments and supported shell prefixes in a command's words.

	Args:
		words: The decoded tokens in one command.

	Returns:
		The index of the program, or the length of the words if there is none.
	"""
	# The next word to check before the executable.
	index = 0
	while index < len(words):
		# The next possible prefix or program name.
		word = words[index]
		if word in BUILTIN_PREFIXES or ASSIGNMENT.match(word):
			index += 1
		elif word == "env":
			index += 1
			while index < len(words) and (words[index].startswith("-") or ASSIGNMENT.match(words[index])):
				index += 1
		else:
			break
	return index


def tool_arguments(command: Command) -> tuple[str, ...]:
	"""Recognise a check tool invoked as a Python module as well as an executable.

	Args:
		command: The command after tokenisation.

	Returns:
		The tool name and arguments used for the common-check rule.
	"""
	# A wrapper such as uv run can launch Python with the same arguments as a direct call.
	tool = unwrap_package_manager(command)
	if len(tool) > 2 and tool[1] == "-m" and tool[2] in ("pytest", "mypy", "ruff"):
		if re.fullmatch(r"python(?:3(?:\.[0-9]+)?)?", os.path.basename(tool[0])):
			return tool[2:]
	return tool


def unwrap_package_manager(command: Command) -> tuple[str, ...]:
	"""Find the executable and arguments after any supported package manager wrapper.

	Args:
		command: The command after tokenisation.

	Returns:
		The tool's arguments, starting with its executable, or an empty tuple.
	"""
	# The executable name, which may belong to a package manager.
	name = command.name
	# The arguments in which to look for the executable.
	args = command.argv[1:]
	# pnpm takes options such as --filter before its subcommand or tool.
	if name == "pnpm":
		args = args[skip_wrapper_options(name, args):]

	# The optional subcommand that tells the wrapper to run a tool.
	subcommand = args[0] if args else ""
	if (name, subcommand) in RUN_SUBCOMMANDS:
		args = args[1:]
	elif name == "pnpm":
		return args
	elif name not in ("npx", "bunx", "yarn", "uvx"):
		return command.argv

	return args[skip_wrapper_options(name, args):]


def skip_wrapper_options(name: str, args: tuple[str, ...]) -> int:
	"""Find where a wrapper's own options end.

	Args:
		name: The wrapper executable, which decides which options take a value.
		args: The wrapper arguments, starting at its first possible option.

	Returns:
		The index of the first argument that is not a wrapper option or its value.
	"""
	# The position of the next wrapper argument to check.
	index = 0
	while index < len(args) and args[index].startswith("-"):
		# The wrapper option that may consume an additional argument.
		option = args[index]
		index += 2 if option in WRAPPER_VALUE_OPTIONS[name] else 1
		if name == "npx" and option == "--":
			break

	return index


def runs_check_tool(command: Command) -> bool:
	"""Tell whether a command invokes a common check tool.

	Args:
		command: The command after tokenisation.

	Returns:
		True for check tool calls other than standalone help or version requests.
	"""
	# The tool and its own arguments, after any wrapper options.
	tool = tool_arguments(command)
	return bool(tool and os.path.basename(tool[0]) in CHECK_TOOLS and tool[1:] not in (("--help",), ("--version",)))


def registry_location(commands: list[Command], cwd: str) -> RegistryLocation:
	"""Resolve a leading cd when the folder can be determined for the entire line.

	Args:
		commands: The commands in the order they appear.
		cwd: The session folder supplied by the hook runner.

	Returns:
		The lookup folder, or the session folder for manual checks alone.
	"""
	# A tokenisation error can hide a later folder change.
	if any(not command.parsed for command in commands):
		return RegistryLocation(cwd, folder_uncertain=True)

	# Directory changes can affect later commands and cannot all be reproduced.
	changes = [command for command in commands if command.name in ("cd", "pushd", "popd")]
	if not changes:
		return RegistryLocation(cwd)

	# A single leading cd outside parentheses can apply to the rest of the line.
	first = commands[0]
	if len(changes) != 1 or changes[0] is not first or first.grouped or first.separator not in ("&&", ";", "\n"):
		return RegistryLocation(cwd, folder_uncertain=True)
	if len(first.raw) != 2 or first.raw[0] != "cd" or not first.replaceable:
		return RegistryLocation(cwd, folder_uncertain=True)

	# A literal path needs no shell expansion.
	path = first.words[1]
	if path.startswith("-") or not re.fullmatch(r"[\w./ -]+", path):
		return RegistryLocation(cwd, folder_uncertain=True)

	# The hook reads CDPATH from its own environment, so values set only in the user's shell profile are invisible.
	if os.environ.get("CDPATH") and not path.startswith(("/", "./", "../")):
		return RegistryLocation(cwd, folder_uncertain=True)

	# Preserve the spelling of a symlinked folder for the registry lookup.
	directory = os.path.abspath(os.path.join(cwd, path))
	if not os.path.isdir(directory):
		return RegistryLocation(cwd, folder_uncertain=True)
	return RegistryLocation(directory)


def read_registrations(directory: str) -> list[dict]:
	"""Read the project's registrations once, allowing an unavailable registry.

	Args:
		directory: The folder from which agent-run should find the project.

	Returns:
		The registry's command records, or an empty list.
	"""
	try:
		# The decoded response to the single list request.
		reply = json.loads(run_tool(directory, "agent-run", "list", "--json"))
		# The registration entries reported by the project.
		records = reply["data"]["commands"]
		if reply["ok"] is True and isinstance(records, list):
			return records
	except (KeyError, TypeError, ValueError, RecursionError):
		pass
	return []


def run_tool(directory: str, *argv: str) -> str:
	"""Read local tool output, allowing missing executables and failed lookups.

	Args:
		directory: The folder to run the tool in.
		argv: The executable followed by its arguments.

	Returns:
		Standard output on success, or an empty string.

	Raises:
		subprocess.TimeoutExpired: The tool did not return within five seconds.
	"""
	# A shell's logical PWD preserves the spelling of symlinked project paths.
	environment = {**os.environ, "PWD": os.path.abspath(directory)}
	try:
		return subprocess.check_output(argv, cwd=directory, env=environment, stderr=subprocess.DEVNULL, text=True,
									   timeout=5)
	except (OSError, ValueError, subprocess.CalledProcessError):
		return ""


def find_registration(
	commands: list[Command], records: list[dict], directory: str, root: str,
) -> RegistrationMatch | None:
	"""Pick a manual match first, then prefer the earliest command and longest match.

	Args:
		commands: Commands that warrant a registry lookup.
		records: The registration records for the project.
		directory: The folder the command runs in.
		root: The Git root, or an empty string when replacements are unavailable.

	Returns:
		The winning match, if any. Replacements require the registration's own folder.
	"""
	# Eligible matches paired with their position in the original line.
	matches = []
	# The resolved folder used for working-directory comparisons.
	physical_directory = os.path.realpath(directory)
	for index, command in enumerate(commands):
		for record in records:
			# The current registration if it applies to this command.
			match = match_registration(command, record, physical_directory, root)
			if match:
				matches.append((index, match))

	# The match with priority over all other eligible registrations.
	best = min(matches, key=lambda item: (not item[1].manual, item[0], -item[1].count), default=None)
	return best[1] if best else None


def match_registration(command: Command, record: dict, directory: str, root: str) -> RegistrationMatch | None:
	"""Check a registry record's arguments and the conditions for a replacement.

	Args:
		command: The parsed invocation to compare.
		record: One entry from agent-run list.
		directory: The physical folder of the invocation.
		root: The Git root, or an empty string when replacements are unavailable.

	Returns:
		A match when the argv agrees and the guard can refuse the call.
	"""
	if not isinstance(record, dict):
		return None

	# The registered argument prefix.
	argv = record.get("argv")
	if not isinstance(argv, list) or not argv or command.argv[:len(argv)] != tuple(argv):
		return None

	# Whether a person must run the command.
	manual = record.get("manual") is True
	# The registration name used in a named replacement.
	name = record.get("name")
	# The check's folder relative to the Git root.
	workdir = record.get("working_directory") or "."
	if manual:
		return RegistrationMatch(command, len(argv), "", True, False, ".")
	if not root or not command.replaceable or not isinstance(name, str) or not name or not isinstance(workdir, str):
		return None

	# The folder in which the registered check runs.
	registration_directory = os.path.join(root, workdir)
	if os.path.isdir(registration_directory) and os.path.realpath(registration_directory) == directory:
		return RegistrationMatch(command, len(argv), name, False, record.get("capability") == "file-list", workdir)
	return None


def replace_invocation(source: str, command: Command, replacement: str) -> str:
	"""Replace one invocation while keeping shell prefixes, redirects and other commands.

	Args:
		source: The original shell command line.
		command: The replaceable command in that line.
		replacement: The invocation to insert.

	Returns:
		The modified shell command line.
	"""
	# The end of the program word, before any arguments or redirections.
	end = command.word_ends[command.program]
	# The start of the program word, after any assignments or shell prefixes.
	start = end - len(command.raw[command.program])
	# Redirections can appear between the program and its arguments.
	redirects = []
	for word, word_end in zip(command.raw[command.program + 1:], command.word_ends[command.program + 1:]):
		# The source between two words can contain output redirections.
		gap = source[end:word_end - len(word)]
		if gap.replace("\\\n", "").strip():
			redirects.append(gap)
		end = word_end

	return source[:start] + replacement + "".join(redirects) + source[end:]


def replacement_command(match: RegistrationMatch) -> str:
	"""Build the named or one-off agent-run command that replaces the matched command.

	Args:
		match: The non-manual registration and the original command words.

	Returns:
		The invocation to insert in the original line.
	"""
	# The original command whose spelling the suggestion preserves.
	command = match.command
	# The first argument after the registered prefix.
	extra_start = command.program + match.count
	# The base command for a named run.
	named = f"agent-run run {shlex.quote(match.name)} --json"
	if extra_start == len(command.raw):
		return named
	if match.file_list and all(re.fullmatch(r"[\w./][\w./ -]*", word) for word in command.words[extra_start:]):
		return named + "".join(f" --file {word}" for word in command.raw[extra_start:])

	# The base command for replaying the original arguments.
	one_off = "agent-run run --json"
	if match.directory != ".":
		one_off += f" --cwd {shlex.quote(match.directory)}"
	return one_off + " -- " + " ".join(command.raw[command.program:])


def refuse(reason: str, source: str, cwd: str, suggestion: str = "") -> int:
	"""Print the matching refusal and return the hook runner's refusal status.

	Args:
		reason: The reason shown at the start of the refusal.
		source: The original shell command.
		cwd: The session folder for a manual run.
		suggestion: The registered replacement, when one is available.

	Returns:
		The hook refusal exit code.
	"""
	# The action to show after the refusal reason.
	guidance = f"Use {suggestion}" if suggestion else f"Run it yourself in a terminal: cd {shlex.quote(cwd)} && {source}"
	print(f"guard-manual-commands: blocked {reason}. {guidance}", file=sys.stderr)
	return 2


def refuse_check_tool(source: str, command: Command, records: list[dict]) -> int:
	"""List the project's registered commands and give a one-off agent-run command.

	Args:
		source: The original shell command line.
		command: The common check tool call to replace.
		records: The project's registry entries.

	Returns:
		The hook refusal exit code.
	"""
	# Names the agent can pass to agent-run, in the order shown by the registry.
	names = ", ".join(
		record["name"] for record in records
		if isinstance(record, dict) and record.get("manual") is not True
		and isinstance(record.get("name"), str) and record["name"]
	)
	# A project may register only commands that a person must run.
	available = f"Registered commands: {names}." if names else "No registered commands are available to agents."
	# Keep the original spelling of the tool and each argument, including the wrapper.
	one_off = "agent-run run --json -- " + " ".join(command.raw[command.program:])
	# Preserve the shell context around the check, including any leading cd.
	suggestion = replace_invocation(source, command, one_off)
	print(f"guard-manual-commands: blocked direct check tool. {available} "
		  f"For a one-off run, use {suggestion}", file=sys.stderr)
	return 2


if __name__ == "__main__":
	sys.exit(main())
