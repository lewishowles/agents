#!/usr/bin/env python3
"""List the dependency upgrades in the current project that can change behaviour.

Run it from a project folder. It asks npm-check-updates (ncu) for newer versions and
compares each with the version package.json asks for. Patch-only upgrades are left
out, except under major version 0, where a patch release can still add features.
"""

import json
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path


# The package.json sections whose versions are compared, matching the ones ncu checks.
DEPENDENCY_SECTIONS = ("dependencies", "devDependencies", "optionalDependencies")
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


def main() -> int:
	"""Print each upgrade worth adopting and each one that can't be compared.

	Returns:
	    Zero on success, or one when package.json or ncu can't be read.
	"""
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
	except (OSError, ValueError) as error:
		print(error, file=sys.stderr)
		return 1
	except subprocess.CalledProcessError as error:
		print(
			error.stderr.strip() or f"ncu failed with exit status {error.returncode}.",
			file=sys.stderr,
		)
		return 1

	for result in select_upgrades(manifest.ranges, proposed, manifest.package_manager):
		print(format_result(result))

	return 0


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

	# An alias shows the published package in brackets, such as "alias-pkg (lodash)".
	display_name = result.package
	if result.package != result.real_package:
		display_name = f"{result.package} ({result.real_package})"
	return f"{display_name}: {result.from_version} to {result.to_version}"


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
