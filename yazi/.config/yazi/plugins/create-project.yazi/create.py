"""Generate a standalone project without overwriting an existing path."""

import argparse
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


C_MAIN = '''#include <stdio.h>

int main(void)
{
	puts("Hello, world!");
	return 0;
}
'''

C_MAKEFILE = '''CC = cc
CPPFLAGS += -Iinclude
CFLAGS ?= -std=c17 -Wall -Wextra -Wpedantic -g
TARGET := build/{name}
SOURCES := $(wildcard src/*.c)
OBJECTS := $(patsubst src/%.c,build/%.o,$(SOURCES))
DEPS := $(OBJECTS:.o=.d)

.PHONY: all run clean
all: $(TARGET)

$(TARGET): $(OBJECTS)
	$(CC) $(LDFLAGS) $^ $(LDLIBS) -o $@

build/%.o: src/%.c | build
	$(CC) $(CPPFLAGS) $(CFLAGS) -MMD -MP -c $< -o $@

build:
	mkdir -p $@

run: $(TARGET)
	./$(TARGET) $(ARGS)

clean:
	rm -rf build

-include $(DEPS)
'''


def run(argv, cwd):
    result = subprocess.run(argv, cwd=cwd, capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip()
                           or f"{argv[0]} exited with code {result.returncode}")


def create(kind, parent, name):
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]*", name):
        raise ValueError("Use a name starting with a Latin letter, followed by letters, digits, - or _.")
    parent = Path(parent).resolve(strict=True)
    target = parent / name
    if target.exists() or target.is_symlink():
        raise ValueError(f"Already exists: {target}")
    if kind not in {"rust", "python", "c"}:
        raise ValueError(f"Unknown project type: {kind}")

    # Keep Cargo/uv workspace discovery away from the destination's ancestors.
    # copytree refuses an existing destination, including a race with another creator.
    with tempfile.TemporaryDirectory(prefix="yazi-project-") as temporary:
        staging = Path(temporary) / name
        staging.mkdir()
        if kind == "rust":
            run(["cargo", "init", "--bin", "--name", name, "--vcs", "none", "."], staging)
            (staging / ".gitignore").write_text("/target/\n", encoding="utf-8")
        elif kind == "python":
            run(["uv", "init", "--app", "--name", name, "--vcs", "none",
                 "--no-workspace", "--offline", "--no-python-downloads", "."], staging)
            (staging / ".gitignore").write_text(
                ".venv/\n__pycache__/\n*.py[cod]\n.pytest_cache/\n.ruff_cache/\n", encoding="utf-8")
        else:
            (staging / "src").mkdir()
            (staging / "include").mkdir()
            (staging / "include/.gitkeep").touch()
            (staging / "src/main.c").write_text(C_MAIN, encoding="utf-8")
            (staging / "Makefile").write_text(C_MAKEFILE.format(name=name), encoding="utf-8")
            (staging / ".gitignore").write_text("/build/\n", encoding="utf-8")
            (staging / "README.md").write_text(
                f"# {name}\n\nC17 project. Requires Make and a C compiler.\n\n"
                "- `make` — build with debug symbols\n"
                "- `make run` — build and run (`ARGS=\"...\"` for arguments)\n"
                "- `make clean` — remove build output\n\n"
                "Put sources in `src/` and headers in `include/`.\n", encoding="utf-8")
        shutil.copytree(staging, target)
    return target


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kind", choices=("rust", "python", "c"))
    parser.add_argument("parent", type=Path)
    parser.add_argument("name")
    args = parser.parse_args()
    try:
        create(args.kind, args.parent, args.name)
    except (OSError, ValueError, RuntimeError) as error:
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
