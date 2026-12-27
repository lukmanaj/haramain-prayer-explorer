# Haramain Prayer Explorer

An R Shiny app that runs in the browser using [Posit Shinylive](https://posit-dev.github.io/r-shinylive/).
The included snapshot covers 2,408 prayers listed by [Haramain Recordings](https://haramain.info/library/)
through 27 December 2026. Filter by imam, mosque, prayer type and date to explore the listed surahs and ayah ranges.

## Deploy from your Chromebook

1. Extract the ZIP. Create a new GitHub repository, for example `haramain-prayer-explorer`, and initialize it with a README so its `main` branch exists. Free GitHub Pages hosting uses a public repository. Anyone with the published URL can open the app and inspect the bundled data.
2. On GitHub, use **Add file → Upload files**. Drag the extracted repository contents into the upload area so that `app/`, `wasm-packages/` and `build.py` sit at the repository root. Include the hidden `.github/` folder. If your file picker skips it, use **Add file → Create new file**, enter `.github/workflows/deploy.yml`, and paste in the supplied workflow.
3. In **Settings → Pages**, set **Source** to **GitHub Actions**.
4. Open **Actions → Deploy Haramain Explorer → Run workflow** and choose `main`. Once the deployment succeeds, copy the link from **Settings → Pages**. For a standard project repository it looks like `https://YOUR-USERNAME.github.io/haramain-prayer-explorer/`.

GitHub Actions builds the static app. Visitors open the link in Chrome without installing R or RStudio. The first load fetches the R runtime and can take a moment. Keep the trailing slash in the project URL so the app loads in its intended path.

## Update the dataset

Replace the five CSVs in `app/data/` with the matching files from the refreshed
archive and commit to `main`. The workflow rebuilds and deploys the app. The date
limits and prayer counts are read from the CSVs. Missing ayah ranges and
prayer-level attribution are shown as supplied by the archive.

## Build locally if needed

Use Python 3.11 or newer with the official [Shinylive 0.11.2 release](https://github.com/posit-dev/shinylive/releases/tag/v0.11.2).

    python3 build.py shinylive-0.11.2.tar.gz dist

The build verifies the release checksum and includes the bundled webR packages
from [the r-wasm repository](https://repo.r-wasm.org/) for R 4.6. To serve the
build locally, use an HTTP server at `localhost`; opening the index as a file
cannot start its service worker.

