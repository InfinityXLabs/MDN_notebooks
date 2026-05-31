#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

INTERACTIVE=0
PROJECT_NAME=""
PROJECT_DESCRIPTION=""
PYTHON_VERSION=""
PYTHON_RANGE=""
CLEAR_DESCRIPTION=0

# Track whether values were explicitly provided by the caller.
PYTHON_WAS_EXPLICIT=0
PYTHON_RANGE_WAS_EXPLICIT=0

usage() {
  cat <<EOF
Usage:
  bash scripts/${SCRIPT_NAME} [--interactive] [--name NAME] [--description DESC] [--clear-description] [--python VERSION] [--python-range RANGE]

Examples:
  bash scripts/${SCRIPT_NAME}
  bash scripts/${SCRIPT_NAME} --interactive
  bash scripts/${SCRIPT_NAME} --name my-tool --python 3.12
  bash scripts/${SCRIPT_NAME} --python 3.10 --python-range ">=3.10,<3.13"
  bash scripts/${SCRIPT_NAME} --clear-description
EOF
}

require_command() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: required command not found: $cmd" >&2
    exit 1
  fi
}

normalize_project_name() {
  printf '%s' "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | sed -E \
      -e 's/[ _]+/-/g' \
      -e 's/[^a-z0-9._-]+/-/g' \
      -e 's/^[.-]+//' \
      -e 's/[.-]+$//' \
      -e 's/-+/-/g'
}

escape_toml_string() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '%s' "$s"
}

prompt_with_default() {
  local label="$1"
  local default_value="$2"
  local reply

  if [[ -n "${default_value}" ]]; then
    read -r -p "${label} [${default_value}]: " reply
    printf '%s' "${reply:-$default_value}"
  else
    read -r -p "${label}: " reply
    printf '%s' "$reply"
  fi
}

extract_project_field() {
  local field="$1"
  awk -v field="$field" '
    /^\[project\][[:space:]]*$/ { in_project=1; next }
    in_project && /^\[[^]]+\][[:space:]]*$/ { exit }
    in_project && $0 ~ ("^" field "[[:space:]]*=[[:space:]]*\"") {
      line = $0
      sub("^" field "[[:space:]]*=[[:space:]]*\"", "", line)
      sub("\"[[:space:]]*$", "", line)
      print line
      exit
    }
  ' pyproject.toml
}

update_pyproject() {
  local new_name="$1"
  local new_desc="$2"
  local new_req="$3"
  local desc_mode="$4"
  local tmp_file

  tmp_file="$(mktemp)"

  awk \
    -v new_name="$new_name" \
    -v new_desc="$new_desc" \
    -v new_req="$new_req" \
    -v desc_mode="$desc_mode" '
    function flush_missing_fields() {
      if (in_project) {
        if (!seen_name) print "name = \"" new_name "\""
        if (desc_mode == "set" && !seen_desc) print "description = \"" new_desc "\""
        if (!seen_req) print "requires-python = \"" new_req "\""
      }
    }

    BEGIN {
      in_project = 0
      seen_name = 0
      seen_desc = 0
      seen_req = 0
    }

    /^\[project\][[:space:]]*$/ {
      in_project = 1
      seen_name = 0
      seen_desc = 0
      seen_req = 0
      print
      next
    }

    in_project && /^\[[^]]+\][[:space:]]*$/ {
      flush_missing_fields()
      in_project = 0
      print
      next
    }

    in_project {
      if ($0 ~ /^name[[:space:]]*=/) {
        print "name = \"" new_name "\""
        seen_name = 1
        next
      }
      if ($0 ~ /^description[[:space:]]*=/) {
        if (desc_mode == "set") {
          print "description = \"" new_desc "\""
        }
        seen_desc = 1
        next
      }
      if ($0 ~ /^requires-python[[:space:]]*=/) {
        print "requires-python = \"" new_req "\""
        seen_req = 1
        next
      }
    }

    { print }

    END {
      flush_missing_fields()
    }
  ' pyproject.toml > "${tmp_file}"

  mv "${tmp_file}" pyproject.toml
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --interactive|-i)
      INTERACTIVE=1
      shift
      ;;
    --name)
      PROJECT_NAME="${2:-}"
      shift 2
      ;;
    --description)
      PROJECT_DESCRIPTION="${2:-}"
      shift 2
      ;;
    --clear-description)
      CLEAR_DESCRIPTION=1
      shift
      ;;
    --python)
      PYTHON_VERSION="${2:-}"
      PYTHON_WAS_EXPLICIT=1
      shift 2
      ;;
    --python-range)
      PYTHON_RANGE="${2:-}"
      PYTHON_RANGE_WAS_EXPLICIT=1
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ "${CLEAR_DESCRIPTION}" -eq 1 && -n "${PROJECT_DESCRIPTION}" ]]; then
  echo "Error: use either --description or --clear-description, not both" >&2
  exit 1
fi

require_command uv
require_command awk
require_command sed
require_command mktemp

if [[ ! -f "pyproject.toml" ]]; then
  echo "Error: pyproject.toml not found in ${REPO_ROOT}" >&2
  exit 1
fi

CURRENT_PROJECT_NAME="$(extract_project_field "name" || true)"
CURRENT_PROJECT_DESCRIPTION="$(extract_project_field "description" || true)"
CURRENT_REQUIRES_PYTHON="$(extract_project_field "requires-python" || true)"

if [[ -f ".python-version" ]]; then
  CURRENT_PYTHON_VERSION="$(tr -d '[:space:]' < .python-version)"
else
  CURRENT_PYTHON_VERSION=""
fi

REPO_DIR_NAME="$(basename "${REPO_ROOT}")"
DEFAULT_PROJECT_NAME="${CURRENT_PROJECT_NAME:-}"
DEFAULT_PROJECT_DESCRIPTION="${CURRENT_PROJECT_DESCRIPTION:-}"
DEFAULT_PYTHON_VERSION="${CURRENT_PYTHON_VERSION:-}"
DEFAULT_PYTHON_RANGE="${CURRENT_REQUIRES_PYTHON:-}"

if [[ -z "${DEFAULT_PROJECT_NAME}" || "${DEFAULT_PROJECT_NAME}" == "TEMPLATE_PROJECT_NAME" ]]; then
  DEFAULT_PROJECT_NAME="$(normalize_project_name "${REPO_DIR_NAME}")"
fi

if [[ "${DEFAULT_PROJECT_DESCRIPTION}" == "TEMPLATE_PROJECT_DESCRIPTION" ]]; then
  DEFAULT_PROJECT_DESCRIPTION=""
fi

if [[ -z "${DEFAULT_PYTHON_VERSION}" ]]; then
  DEFAULT_PYTHON_VERSION="3.12"
fi

if [[ -z "${DEFAULT_PROJECT_NAME}" ]]; then
  DEFAULT_PROJECT_NAME="my-project"
fi

if [[ "${DEFAULT_PYTHON_RANGE}" == "TEMPLATE_PROJECT_REQUIRES_PYTHON" ]]; then
  DEFAULT_PYTHON_RANGE=""
fi

if [[ "${INTERACTIVE}" -eq 1 ]]; then
  echo
  echo "Detected repo directory: ${REPO_DIR_NAME}"
  echo

  PROJECT_NAME="$(prompt_with_default "Project name" "${PROJECT_NAME:-$DEFAULT_PROJECT_NAME}")"

  echo
  echo "Available Python versions from uv:"
  uv python list || true
  echo

  PROJECT_NAME="$(normalize_project_name "${PROJECT_NAME}")"

  PYTHON_VERSION="$(prompt_with_default "Python version" "${PYTHON_VERSION:-$DEFAULT_PYTHON_VERSION}")"
  if [[ -n "${PYTHON_VERSION}" ]]; then
    PYTHON_WAS_EXPLICIT=1
  fi

  current_range_display="${DEFAULT_PYTHON_RANGE:-<none>}"
  echo
  echo "Current Python support range: ${current_range_display}"
  echo "Range prompt behavior:"
  echo "  - press Enter to derive from the chosen Python version"
  echo "  - type = to keep the current existing range"
  echo "  - type an explicit range like >=3.10,<3.13 to override"
  read -r -p "Python support range: " range_reply

  if [[ "${range_reply}" == "=" ]]; then
    PYTHON_RANGE="${DEFAULT_PYTHON_RANGE}"
    if [[ -n "${PYTHON_RANGE}" ]]; then
      PYTHON_RANGE_WAS_EXPLICIT=1
    fi
  elif [[ -n "${range_reply}" ]]; then
    PYTHON_RANGE="${range_reply}"
    PYTHON_RANGE_WAS_EXPLICIT=1
  else
    PYTHON_RANGE=""
    PYTHON_RANGE_WAS_EXPLICIT=0
  fi

  if [[ "${CLEAR_DESCRIPTION}" -eq 0 ]]; then
    PROJECT_DESCRIPTION="$(prompt_with_default "Project description (optional; type '-' to clear)" "${PROJECT_DESCRIPTION:-$DEFAULT_PROJECT_DESCRIPTION}")"
    if [[ "${PROJECT_DESCRIPTION}" == "-" ]]; then
      CLEAR_DESCRIPTION=1
      PROJECT_DESCRIPTION=""
    fi
  fi
else
  PROJECT_NAME="${PROJECT_NAME:-$DEFAULT_PROJECT_NAME}"
  PYTHON_VERSION="${PYTHON_VERSION:-$DEFAULT_PYTHON_VERSION}"

  if [[ "${CLEAR_DESCRIPTION}" -eq 0 ]]; then
    PROJECT_DESCRIPTION="${PROJECT_DESCRIPTION:-$DEFAULT_PROJECT_DESCRIPTION}"
  else
    PROJECT_DESCRIPTION=""
  fi

  # Important rule:
  # - if --python-range is explicitly provided, use it
  # - else if --python is explicitly provided, derive the range from that Python version
  # - else keep the current existing range on reruns
  if [[ "${PYTHON_RANGE_WAS_EXPLICIT}" -eq 1 ]]; then
    :
  elif [[ "${PYTHON_WAS_EXPLICIT}" -eq 1 ]]; then
    PYTHON_RANGE=""
  else
    PYTHON_RANGE="${DEFAULT_PYTHON_RANGE}"
  fi
fi

PROJECT_NAME="$(normalize_project_name "${PROJECT_NAME}")"
if [[ -z "${PROJECT_NAME}" ]]; then
  echo "Error: project name resolved to an empty value" >&2
  exit 1
fi

if [[ ! "${PYTHON_VERSION}" =~ ^[0-9]+\.[0-9]+([.][0-9]+)?$ ]]; then
  echo "Error: Python version must look like 3.12 or 3.12.7" >&2
  exit 1
fi

PYTHON_MM="$(printf '%s' "${PYTHON_VERSION}" | awk -F. '{print $1 "." $2}')"
PY_MAJOR="$(printf '%s' "${PYTHON_MM}" | awk -F. '{print $1}')"
PY_MINOR="$(printf '%s' "${PYTHON_MM}" | awk -F. '{print $2}')"
NEXT_MINOR="$((PY_MINOR + 1))"
PIN_VERSION="${PYTHON_MM}"

if [[ -n "${PYTHON_RANGE}" ]]; then
  REQUIRES_PYTHON="${PYTHON_RANGE}"
else
  REQUIRES_PYTHON=">=${PY_MAJOR}.${PY_MINOR},<${PY_MAJOR}.${NEXT_MINOR}"
fi

ESCAPED_PROJECT_NAME="$(escape_toml_string "${PROJECT_NAME}")"
ESCAPED_PROJECT_DESCRIPTION="$(escape_toml_string "${PROJECT_DESCRIPTION}")"
ESCAPED_REQUIRES_PYTHON="$(escape_toml_string "${REQUIRES_PYTHON}")"

if [[ "${CLEAR_DESCRIPTION}" -eq 1 ]]; then
  DESC_MODE="clear"
elif [[ -n "${PROJECT_DESCRIPTION}" ]]; then
  DESC_MODE="set"
else
  DESC_MODE="clear"
fi

echo
echo "Configuring project:"
echo "  name              = ${PROJECT_NAME}"
if [[ "${DESC_MODE}" == "set" ]]; then
  echo "  description       = ${PROJECT_DESCRIPTION}"
else
  echo "  description       = <omitted>"
fi
echo "  python requested  = ${PYTHON_VERSION}"
echo "  python pinned     = ${PIN_VERSION}"
echo "  requires-python   = ${REQUIRES_PYTHON}"
echo

# Update project metadata first, because uv validates the Python pin
# against the project's current requires-python constraint.
update_pyproject \
  "${ESCAPED_PROJECT_NAME}" \
  "${ESCAPED_PROJECT_DESCRIPTION}" \
  "${ESCAPED_REQUIRES_PYTHON}" \
  "${DESC_MODE}"

uv python install "${PYTHON_VERSION}"
uv python pin "${PIN_VERSION}"
uv sync

if [[ -f ".env.template" ]] && grep -q 'op://' .env.template; then
  if ! command -v op >/dev/null 2>&1; then
    echo
    echo "Warning: .env.template contains 1Password secret references (op://...),"
    echo "but the 1Password CLI 'op' is not installed."
    echo "Install 'op' before running 'direnv allow'."
  fi
fi

cat <<EOF

Initialization complete.

Next steps:
  1. Review pyproject.toml
  2. If .env.template contains 1Password references, ensure 'op' is installed and signed in
  3. Run: direnv allow
  4. Start working:
       uv run python -V

Optional:
  - Re-run later:
      bash scripts/${SCRIPT_NAME} --interactive
EOF