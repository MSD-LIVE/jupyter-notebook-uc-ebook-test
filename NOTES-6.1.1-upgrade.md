# uc-ebook-test notebook on the JupyterHub 6.1.1 base image

Date: 2026-11-30. Branch `emudhra-ca-update-v2`. Base: `msdlive-platform` `jupyter/base-jupyter-notebook`
(see `NOTES-6.1.1-upgrade.md`).
Changed: `Dockerfile`, two notebooks, `notebooks/functions/eBook_SD_helpers.py`, `docker-compose.yml`.

Base image (new): Python 3.13.18, numpy 2.5.4, pandas 3.1.0, scipy 1.18.1, pip 26.2.2, certifi 2026.10.23.

## What changed in `Dockerfile`

- `ARG BASE_TAG=latest` before `FROM` (same pattern as rgcam; the shared build workflow passes `dev` for dev builds).
- The msdbook data directory was created with a hard-coded `/opt/conda/lib/python3.11/...` path. On the Python 3.13 base that
  path is wrong and `install_package_data()` failed with `FileNotFoundError`. It is now created from `msdbook.package_data.get_data_directory()`.
- The Zenodo download is retried (3 attempts, 600 s each). `requests.get()` in msdbook has no timeout, and the download hung for about 34 minutes in an earlier attempt.
- A build-time check fails the build if no `.csv`/`.npy`/`.txt` files were installed.
- `pip install . "pandas<3"`: SALib 1.5.1 calls `pd.unique()` on a list, which pandas 3 rejects, so `sobol.analyze` failed in `fishery_dynamics` and `hymod`.
  The base image ships pandas 3; the old base had pandas 2.

## Data path: `DATA_DIR`

On AWS the dataset is mounted at `/data` and the base image sets `DATA_DIR=/data`. The notebooks used a relative `data/...` path.

- `Bedford_Greene_SD_tutorial.ipynb`, `Hidden-Markov_Modeling_…ipynb` and `functions/eBook_SD_helpers.py` now use `os.path.join(os.environ.get("DATA_DIR", "/data"), ...)`
  (falls back to `/data` if `DATA_DIR` is not set).
- `docker-compose.yml` mounts `./data:/home/jovyan/data` and sets `DATA_DIR=/home/jovyan/data`. Nothing exists at `/data` locally, so a notebook that hard-codes `/data`
  fails in local testing instead of only on AWS.

## Build result

Built locally on the local new base (`--build-context ghcr.io/msd-live/jupyter/datascience-notebook:latest=docker-image://msdlive-notebook:test`).
msdbook data installed (22 files).

## eMudhra

msdbook (`pyproject.toml`) has no pin that conflicts with the advisory. Only `requests` makes TLS calls (Zenodo download) and it uses the base image's certifi.
Python, pip, conda and certifi come from the base. The only hard pin, `importlib-metadata==4.11.3`, is not TLS related.
Verified 2026-11-30 in the built image (requests 2.34.2, certifi 2026.10.23): `requests.get()` rejects all four advisory test hosts
(`CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate`), while pypi.org, zenodo.org and github.com return 200.

## Dependency downgrade: numpy / pandas / scipy

msdbook requires `numpy<2`, so `pip install .` downgrades numpy 2.5.4 to 1.26.4, pandas 3.1.0 to 3.0.6 and scipy 1.18.1 to 1.17.1. Python 3.13 has wheels for numpy 1.26.4, so it installs.

### `tifffile` (checked 2026-11-30)

- `pip check` reports `tifffile 2026.10.15 requires numpy>=2.1, but you have numpy 1.26.4`. (It also lists `terminado`, which is removed from the base on purpose; ignore it.)
- `tifffile` is only used by `scikit-image` 0.26.0 (the base's `Required-by`). Nothing requires `scikit-image` itself.
- The notebooks do not import `tifffile`, `skimage`, `scikit-image` or `imageio` (searched `notebooks/`, including `functions/`).
- **Real break**: with numpy 1.26.4, `tifffile.imread()` fails with `TypeError: ... unexpected keyword argument 'copy'` (it calls `reshape(..., copy=False)`, which needs numpy 2.1). Writing and importing work.
- Impact: none for the current notebooks. It would matter only if a notebook reads TIFF/GeoTIFF through `tifffile` or `skimage.io`.
- Not tested: other base-image packages that need numpy 2 and are not reported by `pip check`.

## Not done / open

- [ ] **IMPORTANT: `basin_users_logistic_regression.ipynb` fails**: `TypeError: plot_contour_map() takes 10 positional arguments but 11 were given`.
      The notebook passes a `base` argument. msdbook `dev` (what the Dockerfile clones) has no `base` parameter; `main` does.
      `dev` has the latest changes (33 commits not on `main`) and the same notebook on `dev` has the same issue. To confirm with the notebook authors
      (also which branch to track). Not changed here.
- [ ] Build via `docker compose build --pull` once the new base is on GHCR as `latest`.
- [ ] Remove the `terminado`-related note from any checks; it is intentional.
- [ ] **Possible TODO (not part of this work): pin the msdbook clone to a commit or tag instead of `--branch=dev`.**
      The `dev` branch is unpinned, so the build can change (code, `numpy<2`, `importlib-metadata==4.11.3`) without any change in this repo.
      Fits the pinning step (section 11 of `msdlive-platform/jupyter/test-security/UPGRADE_PLAN_EMUDHRA_CA.md`).
- [ ] Possible follow-up: ask the msdbook authors to relax `numpy<2` and `importlib-metadata==4.11.3`.
