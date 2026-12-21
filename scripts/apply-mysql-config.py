#!/usr/bin/env python3
"""Makes the running MySQL match the [mysqld] settings of a config file.

A setting that MySQL can change while it runs is changed with SET GLOBAL. One that it can't is left for a restart, which
the exit status asks for: 0 when everything matches, 3 when a restart is needed, 1 on anything unexpected.

With --check it changes nothing, and exits 0 only if everything matches.
"""

import argparse
import re
import subprocess
import sys

EXIT_MATCHES = 0
EXIT_ERROR = 1
EXIT_RESTART_NEEDED = 3

READ_ONLY_VARIABLE = "ERROR 1238"
SIZE_SUFFIXES = {"K": 1024, "M": 1024**2, "G": 1024**3}
TRUE_WORDS = {"ON", "1", "TRUE", "YES"}
FALSE_WORDS = {"OFF", "0", "FALSE", "NO"}


def read_settings(path: str) -> dict[str, str]:
    """Returns the [mysqld] settings of a config file by their variable names, as MySQL reads them."""
    settings = {}
    section = None
    with open(path) as file:
        for raw_line in file:
            line = raw_line.split("#", 1)[0].strip()
            if not line or line.startswith(";"):
                continue
            if line.startswith("["):
                section = line.strip("[]").strip()
                continue
            if section == "mysqld":
                name, value = parse_option(line)
                settings[name] = value
    return settings


def settings_at_next_start() -> dict[str, str]:
    """Returns what MySQL would start with, from all of its config files. Where several set the same setting, the one
    that MySQL reads last wins."""
    result = subprocess.run(["mysqld", "--print-defaults"], capture_output=True, text=True, check=False)
    if result.returncode != 0:
        raise RuntimeError(f"mysqld --print-defaults failed: {result.stderr.strip()}")
    settings = {}
    for argument in result.stdout.strip().splitlines()[-1].split():
        name, value = parse_option(argument.removeprefix("--"))
        settings[name] = value
    return settings


def parse_option(option: str) -> tuple[str, str]:
    """Returns the variable name and value of an option as written in a config file, without the leading -- of the
    command line: name = value, name, or skip-name."""
    if "=" in option:
        name, value = (part.strip() for part in option.split("=", 1))
    elif option.startswith(("skip-", "skip_")):
        name, value = option[len("skip-") :], "OFF"
    else:
        name, value = option, "ON"
    return name.replace("-", "_"), with_size_suffix_expanded(value)


def with_size_suffix_expanded(value: str) -> str:
    match = re.fullmatch(r"(\d+)([KMG])", value, re.IGNORECASE)
    if not match:
        return value
    return str(int(match.group(1)) * SIZE_SUFFIXES[match.group(2).upper()])


def mysql(statement: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(["mysql", "-N", "-B", "-e", statement], capture_output=True, text=True, check=False)


def running_value(name: str) -> str:
    result = mysql(f"SELECT @@GLOBAL.{name}")
    if result.returncode != 0:
        raise RuntimeError(f"MySQL has no setting {name}: {result.stderr.strip()}")
    return result.stdout.rstrip("\n")


def same(wanted: str, running: str) -> bool:
    if wanted.isdigit() and running.isdigit():
        return int(wanted) == int(running)
    for words in (TRUE_WORDS, FALSE_WORDS):
        if wanted.upper() in words and running.upper() in words:
            return True
    return wanted == running


def as_sql_value(value: str) -> str:
    if value.isdigit() or value.upper() in TRUE_WORDS | FALSE_WORDS:
        return value
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'") + "'"


def change_live(name: str, wanted: str) -> bool:
    """Returns False if MySQL can't change this setting while it runs."""
    result = mysql(f"SET GLOBAL {name} = {as_sql_value(wanted)}")
    if result.returncode == 0:
        now = running_value(name)
        if not same(wanted, now):
            raise RuntimeError(f"{name} is {now} after setting it to {wanted}")
        return True
    if READ_ONLY_VARIABLE in result.stderr:
        return False
    raise RuntimeError(f"MySQL refused {name} = {wanted}: {result.stderr.strip()}")


def overridden_by_other_files(wanted_settings: dict[str, str]) -> list[tuple[str, str, str]]:
    at_start = settings_at_next_start()
    return [
        (name, wanted, at_start.get(name, "nothing"))
        for name, wanted in wanted_settings.items()
        if not same(wanted, at_start.get(name, ""))
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("config")
    parser.add_argument("--check", action="store_true", help="change nothing; exit 0 only if everything matches")
    arguments = parser.parse_args()

    status = EXIT_MATCHES
    try:
        wanted_settings = read_settings(arguments.config)
        overridden = overridden_by_other_files(wanted_settings)
        if overridden:
            # A restart wouldn't give these settings the file's value, so it would only repeat on every deploy.
            for name, wanted, at_start in overridden:
                print(f"{name}: the file says {wanted}, but a config file that MySQL reads later says {at_start}")
            return EXIT_ERROR
        for name, wanted in wanted_settings.items():
            running = running_value(name)
            if same(wanted, running):
                continue
            if arguments.check:
                print(f"{name}: {running}, but the file says {wanted}")
                status = EXIT_ERROR
            elif change_live(name, wanted):
                print(f"{name}: changed from {running} to {wanted} while MySQL runs")
            else:
                print(f"{name}: {running}, and changing it to {wanted} needs a restart")
                status = EXIT_RESTART_NEEDED
    except RuntimeError as error:
        print(error, file=sys.stderr)
        return EXIT_ERROR
    return status


if __name__ == "__main__":
    sys.exit(main())
