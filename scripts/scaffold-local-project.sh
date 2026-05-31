#!/usr/bin/env bash
set -euo pipefail

# Creates a new local project from the local python-project-template repo.
# Intended to live in python-project-template/scripts/ and optionally be
# symlinked to ~/bin/new-python-project.

resolve_script_path() {
  local source="${BASH_SOURCE[0]}"
  while [[ -L "$source" ]]; do
    local dir
    dir="$(cd -P "$(dirname "$source")" && pwd)"
    source="$(readlink "$source")"
    [[ "$source" != /* ]] && source="$dir/$source"
  done
  cd -P "$(dirname "$source")" && pwd
}

SCRIPT_NAME="$(basename "$0")"
SCRIPT_DIR="$(resolve_script_path)"
TEMPLATE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
DEFAULT_TARGET_BASE="${PROJECTS_HOME:-$HOME/src}"
DEFAULT_PY="$(tr -d '[:space:]' < "${TEMPLATE_DIR}/.python-version" 2>/dev/null || printf '3.12')"

TARGET_BASE="$DEFAULT_TARGET_BASE"
PROJECT_NAME=""
PYTHON_VERSION="$DEFAULT_PY"
PYTHON_RANGE=""
PROJECT_DESCRIPTION=""
AUTO_DIRENV_ALLOW=1
INIT_GIT=1

log()   { echo "[$SCRIPT_NAME] $*"; }
warn()  { echo "[$SCRIPT_NAME][WARN] $*" >&2; }
die()   { echo "[$SCRIPT_NAME][ERROR] $*" >&2; exit 1; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Missing required command: $1"
}

usage() {
  cat <<EOF2
Usage:
  $SCRIPT_NAME <project-name> [options]

Options:
  -p, --python VERSION         Pinned Python version for the new project
      --python-range RANGE     Supported Python range for pyproject.toml
  -d, --description TEXT       Project description
      --target-base PATH       Parent directory for new projects (default: $DEFAULT_TARGET_BASE)
      --no-direnv-allow        Do not run 'direnv allow' automatically
      --no-git                 Do not initialize a fresh git repo in the new project
  -h, --help                   Show this help

Examples:
  $SCRIPT_NAME my-test-proj
  $SCRIPT_NAME my-test-proj --python 3.10
  $SCRIPT_NAME my-test-proj --python 3.10 --python-range '>=3.10,<3.13'
  $SCRIPT_NAME my-test-proj --description 'Quick local test scaffold'
  $SCRIPT_NAME my-test-proj --target-base ~/sandbox --no-git
EOF2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--python)
      PYTHON_VERSION="${2:-}"
      [[ -n "$PYTHON_VERSION" ]] || die "Missing value for $1"
      shift 2
      ;;
    --python-range)
      PYTHON_RANGE="${2:-}"
      [[ -n "$PYTHON_RANGE" ]] || die "Missing value for $1"
      shift 2
      ;;
    -d|--description)
      PROJECT_DESCRIPTION="${2:-}"
      [[ -n "$PROJECT_DESCRIPTION" ]] || die "Missing value for $1"
      shift 2
      ;;
    --target-base)
      TARGET_BASE="${2:-}"
      [[ -n "$TARGET_BASE" ]] || die "Missing value for $1"
      shift 2
      ;;
    --no-direnv-allow)
      AUTO_DIRENV_ALLOW=0
      shift
      ;;
    --no-git)
      INIT_GIT=0
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -* )
      die "Unknown option: $1"
      ;;
    *)
      if [[ -z "$PROJECT_NAME" ]]; then
        PROJECT_NAME="$1"
      else
        die "Unexpected extra argument: $1"
      fi
      shift
      ;;
  esac
done

[[ -n "$PROJECT_NAME" ]] || { usage; exit 1; }

require_cmd rsync
require_cmd uv
[[ "$AUTO_DIRENV_ALLOW" -eq 0 ]] || require_cmd direnv
[[ "$INIT_GIT" -eq 0 ]] || require_cmd git

[[ -d "$TEMPLATE_DIR" ]] || die "Template repo directory not found: $TEMPLATE_DIR"
[[ -f "$TEMPLATE_DIR/pyproject.toml" ]] || die "Template repo is missing pyproject.toml: $TEMPLATE_DIR"
[[ -f "$TEMPLATE_DIR/scripts/init-project.sh" ]] || die "Template repo is missing scripts/init-project.sh: $TEMPLATE_DIR"

mkdir -p "$TARGET_BASE"
PROJECT_DIR="$TARGET_BASE/$PROJECT_NAME"
[[ ! -e "$PROJECT_DIR" ]] || die "Directory already exists: $PROJECT_DIR"

log "Scaffolding new local project from template repo"
log "  template: $TEMPLATE_DIR"
log "  target:   $PROJECT_DIR"

rsync -a \
  --exclude='.git' \
  --exclude='.DS_Store' \
  --exclude='.venv' \
  --exclude='.direnv' \
  --exclude='.envrc.local' \
  --exclude='.env' \
  "$TEMPLATE_DIR/" "$PROJECT_DIR/"

cd "$PROJECT_DIR"

INIT_ARGS=(--name "$PROJECT_NAME" --python "$PYTHON_VERSION")
if [[ -n "$PYTHON_RANGE" ]]; then
  INIT_ARGS+=(--python-range "$PYTHON_RANGE")
fi
if [[ -n "$PROJECT_DESCRIPTION" ]]; then
  INIT_ARGS+=(--description "$PROJECT_DESCRIPTION")
else
  INIT_ARGS+=(--clear-description)
fi

log "Running project initializer..."
bash scripts/init-project.sh "${INIT_ARGS[@]}"

if [[ "$INIT_GIT" -eq 1 ]]; then
  log "Initializing fresh git repository..."
  git init >/dev/null
fi

if [[ "$AUTO_DIRENV_ALLOW" -eq 1 ]]; then
  log "Allowing direnv for the new project..."
  direnv allow
fi

log "Project ready: $PROJECT_DIR"
echo
echo "Next steps:"
echo "  cd $PROJECT_DIR"
if [[ "$AUTO_DIRENV_ALLOW" -eq 0 ]]; then
  echo "  direnv allow"
fi
echo "  uv run python -V"
echo "  uv add <package>"
