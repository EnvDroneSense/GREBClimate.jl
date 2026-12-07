---
name: publish-dataset
description: Use after greb_input_data/ is regenerated from raw .bin files, when the DataDep download gives a 404 or a checksum failure, or when asked to cut or update a dataset release.
---

# Publish the dataset

Follow `docs/src/dev/dataset_tools.md`, sections Build, Publish, Verify and Failures. It has the commands and the expected counts.

Rules:

- Publishing a release is public. Ask before `gh release create` or `gh release upload`.
- A changed checksum after a plain regeneration is not expected. Find the cause before you paste the new `DATA_PACKS`.
- Never change the pinned `--mtime`.
- An incompatible format change needs a new tag and a raised `DATASET_VERSION`. Never replace assets that older installs may have cached.
- Never move `greb_input_data/` aside to test the download.
