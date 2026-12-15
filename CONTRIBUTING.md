# Contributing

Small, focused changes are welcome.

## Rules

- Keep the scripts compatible with Ubuntu 22.04 and 24.04 (Kaggle and Colab).
- No fixed passwords. No secrets in the repo.
- Use ASCII in scripts and output.
- Write clear commit messages: one short subject line, then why.

## Before you open a pull request

Run the same checks the GitHub workflow runs:

```bash
for f in scripts/*.sh scripts/pyecloud-*; do
    case "$f" in *.py) continue ;; esac
    head -n 1 "$f" | grep -q bash && bash -n "$f"
done
python3 -m py_compile scripts/*.py
python3 -c "import json; json.load(open('pyecloud_kaggle.ipynb'))"
```

## Adding an app

1. Add the package or download in `scripts/install_apps.sh`.
2. Add its desktop icon and dock item in `scripts/apply_dock.sh`.
3. Add it to `APPROVED` in `scripts/apply_policy.sh` and to
   `/etc/heavenos/app-policy` in `scripts/setup_desktop.sh`.
4. Add it to the app list in `scripts/selfcheck.sh`.
