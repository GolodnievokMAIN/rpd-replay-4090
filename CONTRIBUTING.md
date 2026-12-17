# Contributing

Start with a small, reproducible failure. Include the command, expected behavior and actual behavior. Use invented files and redact paths. Never attach game data, mods, saves or raw logs containing local identifiers.

Run the [local checks](README.md#testing) and the synthetic demo. A parser change needs a round-trip case and a malformed input. A switch change needs a failure test that checks the old tree after rollback. Keep both READMEs in sync. Explain new dependencies.

Original code is licensed under [MIT](LICENSE). Only contribute code you have permission to share. For intentional path changes, review the file list and update the [path baseline](docs/conflict-resolution.md#profile-completeness) in the same change.
