# BASE_TAG: 'latest' for main builds, 'dev' for dev builds (passed by the shared build workflow)
ARG BASE_TAG=latest
FROM ghcr.io/msd-live/jupyter/datascience-notebook:${BASE_TAG}

USER root

RUN git clone --depth=1 --branch=dev https://github.com/IMMM-SFA/msd_uncertainty_ebook.git msd_uncertainty_ebook
# msdbook pins numpy<2, so pip downgrades numpy (and pandas/scipy) from what the base ships.
# pandas<3: SALib 1.5.1 calls pd.unique(list), which pandas 3 rejects (breaks sobol.analyze in the
# fishery_dynamics and hymod notebooks).
RUN cd msd_uncertainty_ebook && pip install . "pandas<3"

# Install msdbook data from Zenodo. Create the data dir for whatever Python the base ships
# (it was hard-coded to python3.11). requests has no timeout, so bound each attempt and retry.
RUN set -e; \
    mkdir -p "$(python -c 'import msdbook.package_data as p; print(p.get_data_directory())')"; \
    for i in 1 2 3; do \
      timeout 600 python -c 'from msdbook.install_supplement import install_package_data; install_package_data()' && break; \
      echo "msdbook data download attempt $i failed"; \
      [ "$i" = 3 ] && exit 1; \
      sleep 10; \
    done

# Fail the build if the data was not installed
RUN python -c "import os, msdbook.package_data as p; d = p.get_data_directory(); n = [f for f in os.listdir(d) if f.endswith(('.csv', '.npy', '.txt'))]; print(d, len(n), 'data files'); assert n, 'msdbook data missing'"

COPY notebooks /home/jovyan/notebooks
