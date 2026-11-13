#!/usr/bin/env bash
# Checks the default skill-list size, skill links, reference files, and retired names.
# The recorded limit is lowered after each skill-family merge.

set -euo pipefail

# The repository containing the canonical skills and validation sources.
REPO_DIR=$(cd "$(dirname "$0")/../.." && pwd)

# Runs the checks in Python, which reads front matter and Markdown links more reliably than shell.
python3 - "$REPO_DIR" <<'PY'
"""Check skill-list size, links, reference files, and retired names without installing skills."""

import re
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit


# The repository containing the canonical skills and validation sources.
REPO_DIR = Path(sys.argv[1]).resolve()
# The largest allowed default skill list, in estimated tokens. After each merge, lower it to a round number a little above the new measured size.
SKILL_LIST_LIMIT = 3000
# The size of Codex's whole skill list for gpt-6-sol, shared with Codex's own and external skills.
CODEX_LIST_BUDGET = 5440
# Skill names removed by merges or cuts; add names here when retiring them.
# The cut debugging and refactoring skills and the merged dependencies skill are left out because their names are ordinary words, so a check for them would flag normal prose.
# The merged code-review skill is left out because Claude Code ships a built-in skill with that name, which source may still mention.
RETIRED_SKILL_NAMES: tuple[str, ...] = (
	"test-unit", "test-e2e", "vue-vite", "vue-router", "vue-pinia", "vue-pinia-colada", "vue-project-stack", "writing-copy", "writing-readme", "web-performance-audit", "boilersuit-generator-authoring", "accessibility-audit", "swift-ui", "library-release", "library-update", "session-retrospective", "friction-review", "insights-review", "codex-insights",
	"app-release", "apple-generators", "project-backport-review", "project-review-commits", "project-review-patches", "project-review-progress", "web-performance",
	"error-handling", "frontend-security", "design-audit",
	"source-extraction", "project-synthesise-feedback", "skill-craft", "agent-config-review",
)
# Retired skill names that are also package names. Any mention inside code spans or code blocks counts as the package,
# so a backticked reference to one of these skills is not reported.
RETIRED_NAMES_ALSO_PACKAGES = frozenset({"vue-router"})
# A Markdown link, capturing its address without any title.
LINK_PATTERN = re.compile(r"\]\((<?[^)\s>]+>?)(?:\s+[^)]*)?\)")
# An inline code span, which holds an example rather than a real link.
INLINE_CODE_PATTERN = re.compile(r"(`+)(.*?)\1")
# A fenced code block, which holds examples rather than real links. The closing fence must match the opening one.
FENCED_CODE_PATTERN = re.compile(r"(?ms)^[ \t]*(`{3,}|~{3,})[^\n]*\n.*?^[ \t]*\1[^\n]*$")


def main() -> int:
	"""Print the skill-list size, report each problem on stderr, and return 1 when any check fails."""
	# Problems found in the skill catalogue.
	problems: list[str] = []
	# Canonical skill files in collection and name order.
	skill_files = sorted((REPO_DIR / "skills").glob("*/*/SKILL.md"))
	# Skill names excluded from setup.
	excluded_skills = read_skill_exclusions()
	# Estimated tokens in the skills Codex lists by default.
	skill_list_size = 0
	# Number of skills included in the size check.
	listed_skill_count = 0

	for skill_file in skill_files:
		# The name and description Codex shows for this skill.
		skill_name, description = read_metadata(skill_file)

		if skill_name not in excluded_skills and allows_implicit_invocation(skill_file):
			# The installed path Codex prints after each description.
			locator = Path.home() / ".agents" / "skills" / skill_name / "SKILL.md"
			# This skill's line in Codex's list, in the format Codex 0.164.0 uses.
			line = f"- {skill_name}: {description} (file: {locator})"
			# Estimate tokens as bytes divided by four, rounded up for each line.
			skill_list_size += (len(line.encode("utf-8")) + 3) // 4
			listed_skill_count += 1

		problems.extend(check_links(skill_file))

	problems.extend(check_retired_names())
	print(
		f"Default skill list: {skill_list_size}/{SKILL_LIST_LIMIT} estimated tokens "
		f"across {listed_skill_count} skills; "
		f"{CODEX_LIST_BUDGET - skill_list_size} tokens remain in Codex's full "
		f"{CODEX_LIST_BUDGET}-token budget."
	)
	if skill_list_size > SKILL_LIST_LIMIT:
		problems.append(
			f"Default skill list exceeds the recorded limit by "
			f"{skill_list_size - SKILL_LIST_LIMIT} estimated tokens."
		)

	for problem in problems:
		print(problem, file=sys.stderr)
	return 1 if problems else 0


def read_skill_exclusions() -> set[str]:
	"""Read the repository skill exclusion list used by setup and doctor.

	Returns:
		The skill names setup leaves out.
	"""
	# The repository list of excluded skill names.
	exclusion_file = REPO_DIR / "scripts" / "skill-exclusions.txt"
	return {
		line for line in exclusion_file.read_text().splitlines()
		if line and not line.startswith("#")
	}


def allows_implicit_invocation(skill_file: Path) -> bool:
	"""Return whether Codex shows a skill in its default list.

	Args:
		skill_file: The canonical SKILL.md whose Codex policy is checked.

	Returns:
		False when the skill's Codex policy requires explicit invocation.
	"""
	# The optional Codex policy file beside the skill.
	policy_file = skill_file.parent / "agents" / "openai.yaml"
	if not policy_file.is_file():
		return True

	# Whether the current line belongs to the policy section.
	in_policy = False

	# This reads only the shape the skills here use: an unindented "policy:" line, then
	# "  allow_implicit_invocation: false" with two spaces, no quotes and no trailing comment.
	for line in policy_file.read_text().splitlines():
		if line == "policy:":
			in_policy = True
			continue
		if in_policy and line and not line[0].isspace():
			break
		if in_policy and line.startswith("  allow_implicit_invocation:"):
			return line.split(":", 1)[1].strip() != "false"

	return True


def read_metadata(skill_file: Path) -> tuple[str, str]:
	"""Read the fields Codex shows for a canonical skill.

	Args:
		skill_file: The canonical SKILL.md to read.

	Returns:
		The skill name and description.

	Raises:
		ValueError: The front matter is missing or incomplete.
	"""
	# Lines in the skill's source file.
	lines = skill_file.read_text().splitlines()
	if not lines or lines[0] != "---":
		raise ValueError(f"Missing front matter: {skill_file}")

	# The position of the closing front matter marker in lines.
	try:
		end = lines.index("---", 1)
	except ValueError as error:
		raise ValueError(f"Missing closing front matter marker: {skill_file}") from error
	# Skill name used in Codex's listing and installed path.
	name = ""
	# Lines that form the description shown by Codex.
	description_lines: list[str] = []
	# Whether an indented description block is being read.
	in_description = False
	for line in lines[1:end]:
		if line.startswith("name:"):
			name = line.removeprefix("name:").strip()
			in_description = False
		elif line.startswith("description:"):
			# The text after the key: the whole description, or a block marker such as ">".
			value = line.removeprefix("description:").strip()
			in_description = value.startswith((">", "|"))
			if not in_description:
				description_lines = [value]
		elif in_description:
			if line.startswith(" ") or not line:
				description_lines.append(line.strip())
			else:
				in_description = False

	if not name or not description_lines:
		raise ValueError(f"Missing name or description: {skill_file}")
	return name, " ".join(description_lines)


def check_links(skill_file: Path) -> list[str]:
	"""Find broken relative links in a skill, and reference files that none of its files link to.

	Skills copied from upstream (those with a SOURCE.md) skip the unlinked-file check, because
	their layout follows the upstream project. Links inside code examples are ignored.

	Args:
		skill_file: The canonical SKILL.md whose links and references are checked.

	Returns:
		The broken-link and orphaned-reference findings.
	"""
	# The skill folder that owns these references.
	skill_dir = skill_file.parent
	# Reference files reached by a link in this skill's own files.
	linked_references: set[Path] = set()
	# Findings for this skill.
	problems: list[str] = []
	# Reference files included in the scan alongside the main skill file.
	reference_files = sorted(path for path in (skill_dir / "references").rglob("*") if path.is_file())

	for source in [skill_file, *reference_files]:
		if source.suffix.lower() not in {".md", ".markdown"}:
			continue

		# The file's text with code examples removed, so only real links remain.
		content = FENCED_CODE_PATTERN.sub("", source.read_text())
		content = INLINE_CODE_PATTERN.sub("", content)
		for match in LINK_PATTERN.finditer(content):
			# The link address without Markdown's optional angle brackets.
			address = match.group(1).strip("<>")
			# The address split into parts, so web links and absolute paths can be skipped.
			parts = urlsplit(address)
			if parts.scheme or parts.netloc or not parts.path or parts.path.startswith("/"):
				continue

			# The actual file named by the relative link.
			target = (source.parent / unquote(parts.path)).resolve()
			if not target.is_file():
				problems.append(f"Broken skill link: {source.relative_to(REPO_DIR)} -> {address}")
				continue
			if target in reference_files:
				linked_references.add(target)

	if not (skill_dir / "SOURCE.md").is_file():
		for reference in reference_files:
			if reference not in linked_references:
				problems.append(f"Orphaned skill reference: {reference.relative_to(REPO_DIR)}")
	return problems


def check_retired_names() -> list[str]:
	"""Find retired skill names still mentioned in maintained source files.

	Names that are also package names are only reported outside code, where they would refer to the skill. Skills copied
	from upstream are skipped, because their text keeps the source's own names.

	Returns:
		One finding for each retired name in each file that still mentions it.
	"""
	# Findings for names that should have disappeared from source.
	problems: list[str] = []
	if not RETIRED_SKILL_NAMES:
		return problems

	# Directories and root files that must use the merged skill names instead.
	source_paths = ("src", "skills", "teams", "scripts", "docs", "README.md", "AGENTS.md")
	for source_path in source_paths:
		# The directory or root file to search.
		root = REPO_DIR / source_path
		for source in (root,) if root.is_file() else root.rglob("*"):
			if not source.is_file():
				continue
			# Skills copied from upstream (those with a SOURCE.md) keep their source's wording, where a retired name can mean
			# something else, such as an iOS folder called accessibility-audit.
			if source_path == "skills":
				# The file's path inside skills/, starting with its collection and skill folder.
				skill_parts = source.relative_to(root).parts
				if len(skill_parts) >= 3 and (root / skill_parts[0] / skill_parts[1] / "SOURCE.md").is_file():
					continue
			# The retired-name list is maintained here, so this file is not a source to scan.
			if source == REPO_DIR / "scripts" / "validate" / "check-skill-list.sh":
				continue
			try:
				# The file's text, searched for retired names.
				content = source.read_text()
			except UnicodeDecodeError:
				continue

			for retired_name in RETIRED_SKILL_NAMES:
				# The file's text with code removed when the name is also a package, since code there means the package.
				text_to_check = content
				if retired_name in RETIRED_NAMES_ALSO_PACKAGES:
					text_to_check = FENCED_CODE_PATTERN.sub("", text_to_check)
					text_to_check = INLINE_CODE_PATTERN.sub("", text_to_check)

				# Match the complete skill name, not part of another name.
				pattern = rf"(?<![\w-]){re.escape(retired_name)}(?![\w-])"
				if re.search(pattern, text_to_check):
					problems.append(f"Retired skill name {retired_name}: {source.relative_to(REPO_DIR)}")
	return problems


if __name__ == "__main__":
	raise SystemExit(main())
PY
