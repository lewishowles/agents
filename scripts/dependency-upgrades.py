#!/usr/bin/env python3
"""Queue meaningful dependency upgrades in the current project.

Run it from a project folder. It asks npm-check-updates (ncu) for newer versions and
compares each with the version package.json asks for. Patch-only upgrades are left
out, except under major version 0, where a patch release can still add features.
"""

import argparse
import json
import re
import subprocess
import sys
from dataclasses import dataclass
from datetime import date
from pathlib import Path


# The package.json sections whose versions are compared, matching the ones ncu checks.
DEPENDENCY_SECTIONS = ("dependencies", "devDependencies", "optionalDependencies")
# The slug prefix that marks tasks this command created.
UPGRADE_TASK_PREFIX = "dependency-upgrades-"
# The error shown when a progress reply lacks a field this command reads.
UNEXPECTED_RESPONSE = "progress returned an unexpected response."
# The title of a new upgrade task in the progress queue.
UPGRADE_TASK_TITLE = "Adopt dependency upgrades"
# The overview of a new upgrade task.
UPGRADE_TASK_OVERVIEW = "Upgrade each listed dependency and adopt worthwhile changes between its recorded versions."
# The completion condition of a new upgrade task, which also accepts improvements recorded as follow-up work.
UPGRADE_TASK_DONE_WHEN = "Each listed dependency is upgraded and worthwhile changes are adopted or recorded as follow-up work."
# Matches a range that is a single version, such as ^1.2.3, ~1.2 or 1, with an optional
# pre-release tag. Compound ranges, tags, Git links and file paths do not match.
VERSION_RANGE = re.compile(
	r"(?:\^|~|>=|=|v)?(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:-(?P<prerelease>[0-9A-Za-z.-]+))?"
)


@dataclass(frozen=True)
class VersionRange:
	"""The lowest version a range allows, and the package it belongs to."""

	# The published package name, which differs from the package.json name for an alias.
	package: str
	# The version without its range prefix, keeping any pre-release tag.
	version: str
	# The major, minor and patch numbers, with missing numbers counted as 0.
	parts: tuple[int, int, int]


@dataclass(frozen=True)
class KeptUpgrade:
	"""An upgrade that can change behaviour, so it is worth adopting."""

	# The name the project uses in package.json.
	package: str
	# The published package name, the same as package unless it is an npm alias.
	real_package: str
	# The version package.json asks for now.
	from_version: str
	# The version ncu proposes.
	to_version: str


@dataclass(frozen=True)
class SkippedUpgrade:
	"""An upgrade whose versions can't be compared, such as a Git link."""

	# The name the project uses in package.json.
	package: str
	# The range package.json asks for, or None when it is in a section not read here.
	current_range: str | None
	# The range ncu proposes.
	proposed_range: str


@dataclass(frozen=True)
class DependencyManifest:
	"""The dependency ranges and package manager recorded in package.json."""

	# The dependency ranges keyed by package name.
	ranges: dict[str, str]
	# The packageManager value, such as pnpm@8.0.0, or None when package.json has none.
	package_manager: str | None


@dataclass(frozen=True)
class UpgradePlan:
	"""The task and chunks to show or write for selected upgrades."""

	# An unfinished task to extend, or None when a new task is needed.
	task: dict | None
	# The slug for a new task, or None when an existing task is reused.
	slug: str | None
	# The packages that still need chunks.
	upgrades: tuple[KeptUpgrade, ...]
	# The packages already covered by a chunk, including done chunks.
	covered_packages: tuple[str, ...]


@dataclass(frozen=True)
class ProgressState:
	"""The queue and existing upgrade chunks read from progress."""

	# The next task in the queue, or None when no task is unfinished.
	next_task: dict | None
	# All project tasks, including completed tasks.
	all_tasks: list[dict]
	# The unfinished upgrade task, when one exists.
	upgrade_task: dict | None
	# The upgrade task's chunks, including completed chunks.
	existing_chunks: list[dict]


def main(argv: list[str] | None = None) -> int:
	"""Create or extend a progress task for meaningful upgrades.

	Args:
	    argv: The command-line arguments, or None to read sys.argv.

	Returns:
	    Zero on success, or one when the project or an external command fails.
	"""
	# The options that control the command's output and writes.
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument(
		"--dry-run",
		action="store_true",
		help="Show planned tasks and chunks without writing them.",
	)
	# The options selected by the caller.
	args = parser.parse_args(argv)

	try:
		# Progress must be available before any upgrade work is planned.
		progress_state = read_progress_state()
	except (OSError, ValueError) as error:
		print(error, file=sys.stderr)
		return 1

	# The package.json of the project in the current folder.
	manifest_path = Path.cwd() / "package.json"
	if not manifest_path.is_file():
		print("package.json was not found in the current directory.", file=sys.stderr)
		return 1

	try:
		# The dependency ranges and package manager recorded in package.json.
		manifest = read_dependencies(manifest_path)
		# The ranges ncu proposes, keyed by dependency name.
		proposed = run_ncu()
	except FileNotFoundError as error:
		if error.filename == "ncu":
			print(
				"ncu was not found. Install it with npm install -g npm-check-updates.",
				file=sys.stderr,
			)
		else:
			print(error, file=sys.stderr)
		return 1
	except (OSError, ValueError) as error:
		print(error, file=sys.stderr)
		return 1
	except subprocess.CalledProcessError as error:
		print(
			error.stderr.strip() or f"ncu failed with exit status {error.returncode}.",
			file=sys.stderr,
		)
		return 1

	# The proposed upgrades and ranges that cannot be compared.
	results = select_upgrades(manifest.ranges, proposed, manifest.package_manager)
	for result in results:
		if isinstance(result, SkippedUpgrade):
			print(format_result(result))

	# The upgrades worth queueing as chunks.
	upgrades = [result for result in results if isinstance(result, KeptUpgrade)]
	if not upgrades:
		print("No dependency upgrades need a task.")
		return 0

	try:
		# The task and chunks to report before any write occurs.
		plan = plan_upgrades(
			upgrades,
			progress_state.upgrade_task,
			progress_state.existing_chunks,
			progress_state.all_tasks,
		)
		print_plan(
			plan, args.dry_run, progress_state.next_task, progress_state.all_tasks
		)
		if plan.upgrades and not args.dry_run:
			write_plan(plan, progress_state.next_task, progress_state.all_tasks)
	except (OSError, ValueError) as error:
		print(error, file=sys.stderr)
		return 1

	return 0


def read_progress_state() -> ProgressState:
	"""Read the queue and any unfinished upgrade task from progress.

	Returns:
	    The next task, all tasks, the open upgrade task and its chunks.

	Raises:
	    ValueError: progress is unavailable or returns an invalid response.
	"""
	# The next task determines where a new upgrade task belongs.
	next_data = run_progress("next")
	if "task" not in next_data:
		raise ValueError(UNEXPECTED_RESPONSE)
	next_task = next_data["task"]
	if next_task is not None:
		validate_task(next_task, ("id",))
	# All tasks reveal an existing upgrade task and any used slug.
	all_tasks = progress_items(run_progress("task", "list", "--all"))
	for task in all_tasks:
		validate_listed_task(task)
	# An unfinished upgrade task can receive new chunks.
	upgrade_task = find_open_upgrade_task(all_tasks)
	# Existing chunks prevent duplicate work, even when a chunk is done.
	existing_chunks = (
		progress_items(run_progress("chunk", "list", upgrade_task["id"], "--all"))
		if upgrade_task is not None
		else []
	)
	for chunk in existing_chunks:
		if not isinstance(chunk, dict) or not isinstance(chunk.get("title"), str):
			raise ValueError(UNEXPECTED_RESPONSE)
	return ProgressState(next_task, all_tasks, upgrade_task, existing_chunks)


def progress_items(data: dict) -> list[dict]:
	"""Read the items array returned by a progress list command.

	Args:
	    data: The successful progress response data.

	Returns:
	    The items from progress.

	Raises:
	    ValueError: The response has no items array.
	"""
	# The listed records, checked to be a list before use.
	items = data.get("items")
	if not isinstance(items, list):
		raise ValueError(UNEXPECTED_RESPONSE)
	return items


def validate_listed_task(task: object) -> None:
	"""Check a task from the task list has the fields used to find and place upgrade tasks.

	Args:
	    task: A task from progress task list.

	Raises:
	    ValueError: A field is missing, or the position or release has the wrong type.
	"""
	validate_task(task, ("id", "slug", "status", "title"))

	if type(task.get("position")) is not int or task["position"] < 1:
		raise ValueError(UNEXPECTED_RESPONSE)

	# A task outside any release has a null release ID.
	release_id = task.get("release_id", False)
	if release_id is not None and not isinstance(release_id, str):
		raise ValueError(UNEXPECTED_RESPONSE)


def validate_task(task: object, fields: tuple[str, ...]) -> None:
	"""Check the task fields read when planning and writing upgrades.

	Args:
	    task: A task returned by progress.
	    fields: The required string fields for this use of the task.

	Raises:
	    ValueError: A required task field is missing or invalid.
	"""
	if not isinstance(task, dict) or any(
		not isinstance(task.get(field), str) or not task[field] for field in fields
	):
		raise ValueError(UNEXPECTED_RESPONSE)


def run_progress(*arguments: str) -> dict:
	"""Run one progress command and return its JSON data.

	Args:
	    arguments: The progress subcommand and its options, without --json.

	Returns:
	    The data object in the successful progress response.

	Raises:
	    ValueError: progress is missing, the project is unavailable, or its response is invalid.
	"""
	# The response from progress, including its structured error code on failure.
	try:
		result = subprocess.run(
			["progress", *arguments, "--json"],
			capture_output=True,
			text=True,
			check=False,
		)
	except FileNotFoundError as error:
		raise ValueError(
			"progress was not found. Install it before queueing upgrades."
		) from error

	try:
		# The decoded JSON response from progress.
		response = json.loads(result.stdout)
	except json.JSONDecodeError as error:
		raise ValueError(result.stderr.strip() or UNEXPECTED_RESPONSE) from error
	if not isinstance(response, dict):
		raise ValueError(UNEXPECTED_RESPONSE)
	if not response.get("ok"):
		# The structured reason progress refused the command.
		problem = response.get("error", {})
		# The error code distinguishes missing Git and progress projects.
		code = problem.get("code") if isinstance(problem, dict) else None
		if code == "not-a-project":
			raise ValueError("The current directory is not inside a Git project.")
		if code == "uninitialised-project":
			raise ValueError(
				"This project has not been initialised in progress. Run progress project init."
			)
		# The human-readable fallback for other progress errors.
		message = problem.get("message") if isinstance(problem, dict) else None
		raise ValueError(
			message if isinstance(message, str) and message else "progress failed."
		)
	if result.returncode != 0:
		raise ValueError(result.stderr.strip() or UNEXPECTED_RESPONSE)
	# The successful command's data object.
	data = response.get("data")
	if not isinstance(data, dict):
		raise ValueError(UNEXPECTED_RESPONSE)
	return data


def find_open_upgrade_task(all_tasks: list[dict]) -> dict | None:
	"""Find the first unfinished task created by this command.

	Args:
	    all_tasks: The project's tasks in queue order.

	Returns:
	    The unfinished upgrade task, or None when there is no such task.
	"""
	return next(
		(
			task
			for task in all_tasks
			if task["slug"].startswith(UPGRADE_TASK_PREFIX) and task["status"] != "done"
		),
		None,
	)


def pick_uncovered(
	upgrades: list[KeptUpgrade], chunks: list[dict]
) -> tuple[KeptUpgrade, ...]:
	"""Keep upgrades that have no chunk in the open task.

	Args:
	    upgrades: The meaningful upgrades returned by ncu.
	    chunks: Every chunk in the open task, including done chunks.

	Returns:
	    The upgrades that still need a chunk.
	"""
	return tuple(
		upgrade
		for upgrade in upgrades
		if not any(
			chunk["title"].startswith(chunk_title_prefix(upgrade.package))
			for chunk in chunks
		)
	)


def chunk_title_prefix(package: str) -> str:
	"""Name a package at the start of an upgrade chunk title.

	Args:
	    package: The name the project uses in package.json.

	Returns:
	    The title prefix shared by every version range for that package.
	"""
	return f"Upgrade {package} from "


def chunk_title(upgrade: KeptUpgrade) -> str:
	"""Name one package and its version range for a progress chunk.

	Args:
	    upgrade: The package and versions to name.

	Returns:
	    The title used when the chunk is printed or written.
	"""
	return f"{chunk_title_prefix(upgrade.package)}{upgrade.from_version} to {upgrade.to_version}"


def display_name(upgrade: KeptUpgrade) -> str:
	"""Show the published package name only when the project uses an alias.

	Args:
	    upgrade: The package and its published package name.

	Returns:
	    The project name, with the published name in brackets for an alias.
	"""
	if upgrade.package != upgrade.real_package:
		return f"{upgrade.package} ({upgrade.real_package})"
	return upgrade.package


def plan_upgrades(
	upgrades: list[KeptUpgrade],
	task: dict | None,
	chunks: list[dict],
	all_tasks: list[dict],
) -> UpgradePlan:
	"""Describe the task and chunks needed for meaningful upgrades.

	Args:
	    upgrades: The meaningful upgrades returned by ncu.
	    task: The unfinished upgrade task, when one exists.
	    chunks: The existing chunks in that task.
	    all_tasks: All project tasks, used to choose a unique slug.

	Returns:
	    The task to create or extend and its new and covered packages.
	"""
	# Only uncovered packages need new chunks.
	uncovered = pick_uncovered(upgrades, chunks)
	# The remaining packages already have a chunk.
	covered = tuple(upgrade.package for upgrade in upgrades if upgrade not in uncovered)
	# A new task needs a slug that has not been used today.
	slug = new_task_slug(all_tasks) if task is None else None
	return UpgradePlan(task, slug, uncovered, covered)


def print_plan(
	plan: UpgradePlan, dry_run: bool, next_task: dict | None, all_tasks: list[dict]
) -> None:
	"""Show the skipped packages and the task the command will create or extend.

	A dry run also says where a new task would go in the queue and lists every
	chunk it would add. A real run leaves chunks to write_plan, which reports
	each one only after progress has saved it.

	Args:
	    plan: The task and chunks selected for this run.
	    dry_run: Whether to word each line as Would ... and list the planned chunks.
	    next_task: The task progress next returned, or None when the queue is empty.
	    all_tasks: Every task in the project, used to look up the next task's title.

	Raises:
	    ValueError: The task list does not include the task progress next returned.
	"""
	for package in plan.covered_packages:
		print(
			f"{package}: skipped because the open upgrade task already has a chunk for this package."
		)
	if not plan.upgrades:
		print("Every dependency upgrade is already covered.")
		return

	if plan.task is None:
		print(
			f"{'Would create' if dry_run else 'Creating'} task: {UPGRADE_TASK_TITLE} ({plan.slug})"
		)
		if dry_run:
			if next_task is None:
				print("Would place task first in the queue")
			else:
				# The next task's entry in the task list, which holds its title.
				matching_task = find_listed_task(next_task, all_tasks)
				print(f"Would place task after: {matching_task['title']}")
	else:
		print(
			f"{'Would extend' if dry_run else 'Extending'} task: {plan.task['title']}"
		)

	if dry_run:
		for upgrade in plan.upgrades:
			# The chunk title identifies its package and version range.
			title = chunk_title(upgrade)
			print(f"Would add chunk: {title}")


def write_plan(
	plan: UpgradePlan, next_task: dict | None, all_tasks: list[dict]
) -> None:
	"""Write the planned task and chunks to progress, reporting a new task's ID and each chunk once it is saved.

	Args:
	    plan: The task and chunks to write.
	    next_task: The task progress next returned, or None when no task is unfinished.
	    all_tasks: The tasks with their positions and releases.

	Raises:
	    ValueError: A progress command fails or returns an invalid response.
	"""
	# Reuse the open task when one was found.
	task = plan.task
	if task is None:
		task = create_upgrade_task(plan, next_task, all_tasks)
		print(f"Created task ID: {task['id']}")

	for upgrade in plan.upgrades:
		# The chunk title identifies the package even after its status changes.
		title = chunk_title(upgrade)
		# The package name shows its published name only for an alias.
		package_name = display_name(upgrade)
		# The description tells the agent which package and releases to review, and asks where each new or improved item could help.
		description = (
			f"Load the dependency-upgrades skill. Bump {package_name} from "
			f"{upgrade.from_version} to {upgrade.to_version} yourself. Inspect every release "
			"in that range, make required changes, and assess every new or improved item "
			"for a place it could help. Report the place and gain, or why it cannot help."
		)
		# The review question checks that every worthwhile change was adopted and that the report covers every new or improved item.
		review_question = (
			f"Were all worthwhile changes in {upgrade.real_package} from {upgrade.from_version} "
			f"to {upgrade.to_version} adopted, and does the report explain where every new "
			"or improved item could help or why it cannot?"
		)
		try:
			run_progress(
				"chunk",
				"add",
				"--task",
				task["id"],
				"--title",
				title,
				"--description",
				description,
				"--review-question",
				review_question,
			)
		except ValueError as error:
			# The original progress error, without a duplicate sentence ending.
			message = str(error).rstrip(".")
			raise ValueError(
				f"Could not add chunk for {upgrade.package}: {message}. Rerun this command to add the remaining uncovered packages."
			) from error
		print(f"Added chunk: {title}")


def create_upgrade_task(
	plan: UpgradePlan, next_task: dict | None, all_tasks: list[dict]
) -> dict:
	"""Create an upgrade task after the next task in its release.

	Args:
	    plan: The upgrade plan whose task needs creating.
	    next_task: The next unfinished task, or None when the queue is empty.
	    all_tasks: The tasks with their positions and releases.

	Returns:
	    The task created by progress.

	Raises:
	    ValueError: The next task is missing or task creation fails.
	"""
	# The progress command that creates the task with its title, overview, completion condition and file.
	command = [
		"task",
		"add",
		"--slug",
		plan.slug,
		"--title",
		UPGRADE_TASK_TITLE,
		"--overview",
		UPGRADE_TASK_OVERVIEW,
		"--done-when",
		UPGRADE_TASK_DONE_WHEN,
		"--file",
		"package.json",
	]
	# The new task's queue position, first when no task is waiting.
	position = 1
	if next_task is not None:
		# The task list contains the position and release missing from progress next.
		matching_task = find_listed_task(next_task, all_tasks)
		position = matching_task["position"] + 1
		# Positions count within a release, so the new task joins the next task's release.
		if matching_task.get("release_id") is not None:
			command.extend(("--release", matching_task["release_id"]))
	command.extend(("--position", str(position)))
	try:
		task = run_progress(*command)
	except ValueError as error:
		# The original progress error, without a duplicate sentence ending.
		message = str(error).rstrip(".")
		raise ValueError(
			f"Could not create the upgrade task: {message}. Rerun this command to try again."
		) from error
	validate_task(task, ("id",))
	return task


def find_listed_task(next_task: dict, all_tasks: list[dict]) -> dict:
	"""Find the task list entry for the task progress next returned.

	progress next gives only the task ID, so the dry run and the real run both
	read the title, position and release from this entry.

	Args:
	    next_task: The task progress next returned.
	    all_tasks: Every task in the project.

	Returns:
	    The matching task from the task list.

	Raises:
	    ValueError: The task list does not include the next task.
	"""
	# The task list entry with the same ID, or None when progress disagrees with itself.
	matching_task = next(
		(item for item in all_tasks if item["id"] == next_task["id"]), None
	)
	if matching_task is None:
		raise ValueError(UNEXPECTED_RESPONSE)
	return matching_task


def new_task_slug(all_tasks: list[dict]) -> str:
	"""Choose today's dated slug, adding -2, -3 and so on when another task already uses it.

	Args:
	    all_tasks: The project's tasks, including completed tasks.

	Returns:
	    A dated slug not used by any existing task.
	"""
	# The dated slug used for the first upgrade task today.
	base = f"{UPGRADE_TASK_PREFIX}{date.today().isoformat()}"
	# The slugs of every task in the project.
	used = {task["slug"] for task in all_tasks}
	# The available slug, with a suffix if today's base was used.
	slug = base
	# The next suffix to try after the dated base.
	suffix = 2
	while slug in used:
		slug = f"{base}-{suffix}"
		suffix += 1
	return slug


def select_upgrades(
	current: dict[str, str], proposed: dict[str, str], package_manager: str | None
) -> list[KeptUpgrade | SkippedUpgrade]:
	"""Decide which proposed upgrades can change behaviour.

	Args:
	    current: The ranges package.json asks for, keyed by dependency name.
	    proposed: The ranges ncu proposes, keyed by dependency name.
	    package_manager: The packageManager value from package.json, or None.

	Returns:
	    The upgrades to keep and the ones that can't be compared, in ncu's order.
	    Patch-only upgrades and ncu's entry for the package manager are left out.
	"""
	# The kept and skipped upgrades found so far.
	results: list[KeptUpgrade | SkippedUpgrade] = []
	for package, new_range in proposed.items():
		# Missing when the name is not in a dependency section read here.
		old_range = current.get(package)
		if old_range is None:
			# ncu lists the package manager under its own name, such as pnpm. Its
			# version is not a dependency, so it is left out.
			if package_manager is not None and package_manager.startswith(
				f"{package}@"
			):
				continue
			results.append(SkippedUpgrade(package, None, new_range))
			continue

		# The lowest version each range allows. An alias that now points at a different
		# package can't be compared.
		old_version = parse_range(package, old_range)
		new_version = parse_range(package, new_range)
		if (
			old_version is None
			or new_version is None
			or old_version.package != new_version.package
		):
			results.append(SkippedUpgrade(package, old_range, new_range))
			continue

		if is_meaningful(old_version.parts, new_version.parts):
			results.append(
				KeptUpgrade(
					package,
					old_version.package,
					old_version.version,
					new_version.version,
				)
			)

	return results


def format_result(result: KeptUpgrade | SkippedUpgrade) -> str:
	"""Describe one kept or skipped upgrade as a line of output.

	Args:
	    result: The upgrade to describe.

	Returns:
	    One line, such as "vite: 7.0.0 to 8.0.0".
	"""
	if isinstance(result, SkippedUpgrade):
		if result.current_range is None:
			return f"{result.package}: skipped, can't compare (not in package.json)"
		return (
			f"{result.package}: skipped, can't compare "
			f"({result.current_range} to {result.proposed_range})"
		)

	return f"{display_name(result)}: {result.from_version} to {result.to_version}"


def read_dependencies(manifest_path: Path) -> DependencyManifest:
	"""Read each dependency's range and the package manager from package.json.

	Args:
	    manifest_path: The project's package.json.

	Returns:
	    The dependency ranges and the packageManager value.

	Raises:
	    OSError: package.json can't be read.
	    ValueError: package.json is not valid JSON, or a section is not a map of
	        names to ranges.
	"""
	# The parsed package.json.
	manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
	if not isinstance(manifest, dict):
		raise ValueError("package.json must contain a JSON object.")

	# The ranges from every section read so far.
	dependencies: dict[str, str] = {}
	for section in DEPENDENCY_SECTIONS:
		# One section's dependencies, where a missing section counts as empty.
		entries = manifest.get(section, {})
		if not isinstance(entries, dict):
			raise ValueError(f"package.json {section} must be a JSON object.")
		for package, version in entries.items():
			if not isinstance(version, str):
				raise ValueError(f"package.json {section}.{package} must be a string.")
			dependencies[package] = version

	# The package manager, which ncu can also include in its upgrade list.
	package_manager = manifest.get("packageManager")
	return DependencyManifest(
		dependencies, package_manager if isinstance(package_manager, str) else None
	)


def run_ncu() -> dict[str, str]:
	"""Ask ncu for the newer range of each outdated dependency.

	Returns:
	    The proposed ranges keyed by dependency name, empty when nothing is out of date.

	Raises:
	    OSError: ncu is not installed or can't be started.
	    CalledProcessError: ncu failed. The error holds its stderr.
	    ValueError: ncu's output is not a map of names to ranges.
	"""
	# ncu's output. Its stderr is captured and shown only on failure, because ncu prints
	# an update-check warning on every run.
	result = subprocess.run(
		["ncu", "--jsonUpgraded"], capture_output=True, text=True, check=False
	)
	if result.returncode != 0:
		raise subprocess.CalledProcessError(
			result.returncode, result.args, result.stdout, result.stderr
		)

	# The upgrade list. ncu prints {} when nothing is out of date.
	try:
		proposed = json.loads(result.stdout)
	except json.JSONDecodeError as error:
		raise ValueError("ncu returned an unexpected upgrade list.") from error
	if not isinstance(proposed, dict) or any(
		not isinstance(key, str) or not isinstance(value, str)
		for key, value in proposed.items()
	):
		raise ValueError("ncu returned an unexpected upgrade list.")
	return proposed


def parse_range(package: str, value: str) -> VersionRange | None:
	"""Find the lowest version a range allows.

	Args:
	    package: The dependency's name in package.json.
	    value: A range from package.json or ncu, which may be an npm alias such as
	        npm:lodash@^4.0.0.

	Returns:
	    The lowest version and its published package name, or None when the range is
	    not a single version, such as a Git link, a file path, a tag or a compound range.
	"""
	# The package the range belongs to, which an npm alias replaces.
	real_package = package
	# The range without any npm alias prefix.
	version_range = value.strip()
	if version_range.startswith("npm:"):
		# Split at the last @ so a scoped name such as @scope/real keeps its own @.
		alias_name, separator, version_range = version_range[4:].rpartition("@")
		if not separator or not alias_name:
			return None
		real_package = alias_name

	# A single-version range. Anything else can't be compared.
	match = VERSION_RANGE.fullmatch(version_range)
	if match is None:
		return None

	# The numeric components, without any pre-release tag.
	numeric_parts = match.group(1, 2, 3)
	# Missing minor and patch numbers count as 0, so ^5 compares as 5.0.0.
	parts = tuple(int(part or 0) for part in numeric_parts)
	# The displayed version keeps the pre-release tag for release review.
	version = ".".join(part for part in numeric_parts if part is not None)
	if match.group("prerelease") is not None:
		version += f"-{match.group('prerelease')}"
	return VersionRange(real_package, version, parts)


def is_meaningful(old: tuple[int, int, int], new: tuple[int, int, int]) -> bool:
	"""Say whether moving between two versions can change behaviour.

	A change to the major or minor number counts. Under major version 0 a patch change
	counts too, because those packages often add features in patch releases.

	Args:
	    old: The major, minor and patch numbers package.json asks for.
	    new: The numbers ncu proposes.

	Returns:
	    True when the upgrade is worth adopting.
	"""
	return old[:2] != new[:2] or (old[0] == 0 and old[2] != new[2])


if __name__ == "__main__":
	sys.exit(main())
