# Python Project Template

A minimal Python project template for macOS and Linux using:

- [`uv`](https://docs.astral.sh/uv/) for Python and dependency management
- [`direnv`](https://direnv.net/) for automatic shell environment loading
- optional [`1Password CLI`](https://developer.1password.com/docs/cli/) for secrets injection from `.env.template`

## Template layout

```text
.
├── .env.template
├── .envrc
├── .gitignore
├── .python-version
├── README.md
├── pyproject.toml
├── uv.lock
└── scripts/
    ├── init-project.sh
    └── scaffold-local-project.sh
```

## 🚀 Quick Start

```bash
git clone <your-new-repo>
cd <your-new-repo>
bash scripts/init-project.sh
direnv allow
```

## Interactive initialization

To choose the project name, description, Python version, or Python support range during initialization:

```bash
bash scripts/init-project.sh --interactive
direnv allow
```

## 🧪 Local scaffolding helper

If you frequently create local throwaway or test projects from this template, keep the local scaffolding helper in this repo and expose it through a symlink in `~/bin`.

Recommended setup:

```bash
ln -sf ~/src/python-project-template/scripts/scaffold-local-project.sh ~/bin/new-python-project
chmod +x ~/src/python-project-template/scripts/scaffold-local-project.sh
```

This gives you a convenient local command:

```bash
new-python-project <project-name>
```

### What it does

The local scaffolding helper:

- copies this template repo into a new local project directory
- excludes local/template state such as `.git`, `.venv`, `.direnv`, `.env`, and `.envrc.local`
- runs `scripts/init-project.sh`
- optionally runs `direnv allow`
- can initialize a fresh git repo for the new project

The helper is intentionally thin. The canonical project customization logic remains in:

```bash
scripts/init-project.sh
```

### Example usage

Create a new local project using the template defaults:

```bash
new-python-project my-test-proj
```

Create a project pinned to Python 3.10:

```bash
new-python-project my-test-proj --python 3.10
```

Create a project pinned to Python 3.10 but declaring support for a broader range:

```bash
new-python-project my-test-proj --python 3.10 --python-range ">=3.10,<3.13"
```

Add a description:

```bash
new-python-project my-test-proj --description "Quick local test scaffold"
```

### Notes

- The helper is meant for **local-only scaffolding**
- The script itself should live in this repo for versioning and maintenance
- The `~/bin/new-python-project` command should be a symlink to the repo-owned script
- If you update the helper in this repo, the symlinked command automatically uses the updated version

## What the initializer does

The initializer will:

- derive a default project name from the repo directory
- update `pyproject.toml`
- optionally set, keep, or clear the project description
- install the requested Python version with `uv` if needed
- pin `.python-version`
- update `project.requires-python`
- run `uv sync`

You can safely run it again later.

## 🐍 Python

Sync dependencies and create the local environment:

```bash
uv sync
```

Add a package:

```bash
uv add <package>
```

Run commands explicitly through `uv`:

```bash
uv run python -V
uv run python -c "print('hello')"
```

After `direnv allow`, your shell will also use the project environment automatically:

```bash
python -V
```

### Python version and support range

This template distinguishes between:

- `.python-version` = the local default interpreter version for the repo
- `project.requires-python` in `pyproject.toml` = the range of Python versions the project claims to support

Examples:

```bash
bash scripts/init-project.sh --python 3.10
```

This pins local use to Python 3.10 and, by default, sets:

```toml
requires-python = ">=3.10,<3.11"
```

If the project genuinely supports multiple minor versions, you can set a broader range:

```bash
bash scripts/init-project.sh --python 3.10 --python-range ">=3.10,<3.13"
```

## 🔐 Secrets

This template uses `.envrc` to load environment variables when you enter the project directory.

### Do I need to create `.env` from `.env.template`?

Usually, **no**.

In this template, `.env.template` is the source file that `.envrc` reads. By default:

- you **edit and commit** `.env.template`
- you **do not need** to create `.env`
- you run `direnv allow`
- `direnv` and `.envrc` load the environment for you

So for the current template design, the normal workflow is:

1. update `.env.template`
2. run `direnv allow` if needed
3. leave and re-enter the directory, or run `direnv reload`

`.env` is ignored by git and is optional. It is only useful if you later decide you want a separate local-only env-file workflow, which is **not** the default model of this template.

### Plain placeholder mode

Your `.env.template` can contain ordinary placeholders or non-secret defaults:

```env
APP_ENV=dev
LOG_LEVEL=INFO
OPENAI_API_KEY=
DATABASE_URL=
```

In this mode, `.envrc` loads those values without requiring 1Password.

### 1Password mode

Your `.env.template` can also contain 1Password references such as:

```env
OPENAI_API_KEY=op://Dev/OpenAI API/api_key
```

In that case:

1. install `op`
2. sign in to 1Password
3. run `direnv allow`

When you enter the repo, `.envrc` will:

- resolve `.env.template` with `op inject`
- cache the resolved env file locally
- load it into your shell

### Optional local overrides

You may create a machine-specific override file in the repo root:

```bash
touch .envrc.local
```

Example:

```bash
export LOG_LEVEL=DEBUG
export AWS_PROFILE=my-dev-profile
```

This file is ignored by git.

Use `.envrc.local` for:

- machine-specific overrides
- local developer settings
- values you do not want committed

## ☁️ AWS

If you use AWS SSO for the project, log in with the appropriate profile:

```bash
aws sso login --profile <project>
```

Typical examples that might live in `.envrc.local` or your shell config:

```bash
export AWS_PROFILE=<project>
export AWS_REGION=ca-central-1
```

## ⚡ Workflow

```text
cd project  → env auto loads
cd ..       → env auto unloads
```

That behavior comes from `direnv`.

If you update `.env.template`, `.envrc`, `.python-version`, `pyproject.toml`, or `uv.lock`, direnv should notice and reload. If needed, run:

```bash
direnv reload
```

## Re-run initialization later

You can re-run the initializer to update metadata or Python version:

```bash
bash scripts/init-project.sh --interactive
```

Or provide values directly:

```bash
bash scripts/init-project.sh --name my-project --python 3.12 --description "My tool"
```

To clear the description explicitly:

```bash
bash scripts/init-project.sh --clear-description
```

## Notes

- `.envrc` is committed to the repo
- `.env.template` is the canonical template env file for this repo
- `.envrc.local` is optional and local-only
- `.venv/`, `.direnv/`, `.env`, and `.envrc.local` are ignored by git
- `uv.lock` should be committed for reproducibility
- `scripts/scaffold-local-project.sh` is the repo-owned local scaffolding helper; `~/bin/new-python-project` can be a symlink to it