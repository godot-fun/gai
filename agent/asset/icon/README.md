# Material Icon Theme file icons

This directory contains the complete SVG file-icon set from the official
Material Icon Theme repository.

## Source

- Repository: https://github.com/material-extensions/vscode-material-icon-theme
- Repository purpose: Material Design file and folder icons for Visual Studio Code
- Source directory: `icons/`
- Synced branch: `main`
- Synced revision: `89aa323701562b3df6faddc30f23b586a1c4ef0d`
- Archive URL for this revision: https://github.com/material-extensions/vscode-material-icon-theme/archive/89aa323701562b3df6faddc30f23b586a1c4ef0d.zip
- License: MIT, as declared by the upstream repository
- Upstream license: https://github.com/material-extensions/vscode-material-icon-theme/blob/main/LICENSE

The upstream `icons/` directory contained 911 SVG files at the time of this
sync. Existing project-specific compatibility files are kept when they are
not present in the upstream directory.

## Updating

To update this directory later:

1. Resolve the latest upstream commit:

   ```powershell
   git ls-remote https://github.com/material-extensions/vscode-material-icon-theme.git HEAD
   ```

2. Download the archive for that commit.

3. Copy only `icons/*.svg` into this directory, replacing matching files.

4. Record the new commit hash and archive URL in this README.

5. Run Godot's asset import so the matching `.import` files are regenerated.

The application maps extensions and special filenames in `agent/common/FileIcon.gd`.
An SVG can be present here without being used until that mapping references it.
