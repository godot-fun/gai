class_name GitIgnore
extends Object

## What the agent ignores: the built-in rule blocks, [constant WORKSPACE_IGNORE_FILES], and the data folder.
## [member ignore_rules] is the single list — [method GitCheckpointManager.ensure_exclude_file] writes it
## into shadow repositories, and workspace search (glob / grep) uses it as skip rules.

# ---------------------------------------------------------------------------
# Ignore rules
# ---------------------------------------------------------------------------

const COMMON_EXCLUDE_RULES := """
# OS metadata
.DS_Store
.AppleDouble
.LSOverride
._*
.Spotlight-V100/
.Trashes/
Thumbs.db
Thumbs.db:encryptable
ehthumbs.db
Desktop.ini
$RECYCLE.BIN/

# Editors and IDEs
.idea/
.vscode/
.vs/
.fleet/
*.code-workspace
*.suo
*.user
*.userosscache
*.sln.docstates
*.swp
*.swo
*~

# Logs, crash dumps, and temporary files
*.log
*.log.*
*.pid
*.pid.lock
*.stackdump
*.dmp
*.tmp
*.temp
tmp*
temp*
*.bak
*.orig
*.rej

# Local environment and secrets
.env
.env.*
!.env.example
!.env.sample

# General caches and test output
.cache/
.coverage
.coverage.*
coverage/
htmlcov/
.nyc_output/
.pytest_cache/
.mypy_cache/
.ruff_cache/
.tox/

# Python
__pycache__/
*.py[cod]
*.pyd
*.egg-info/
.venv/
venv/

# JavaScript and TypeScript
node_modules/
.npm/
.yarn/cache/
.yarn/unplugged/
.pnpm-store/
*.tsbuildinfo
npm-debug.log*
yarn-debug.log*
yarn-error.log*
pnpm-debug.log*

# Frontend build caches
.next/
.nuxt/
.svelte-kit/
.angular/
.parcel-cache/
.turbo/

# Java, Kotlin, and Gradle
.gradle/
*.class

# Rust
target/

# C and C++ build metadata
CMakeFiles/
CMakeCache.txt
cmake_install.cmake
compile_commands.json

# Infrastructure tools
.terraform/
*.tfstate
*.tfstate.*
"""

const LARGE_FILE_EXCLUDE_RULES := """
# Archives
*.7z
*.rar
*.tar
*.tar.gz
*.tgz
*.zip

# Disk images and virtual machines
*.dmg
*.iso
*.vdi
*.vhd
*.vhdx
*.vmdk

# AI models and checkpoints
*.bin
*.ckpt
*.gguf
*.onnx
*.pt
*.pth
*.safetensors

# Database files and dumps
*.db
*.db-shm
*.db-wal
*.dump
*.sqlite
*.sqlite3
"""

const MEDIA_EXCLUDE_RULES := """
# Media and 3D assets are kept out of Agent shadow Git checkpoints and diffs: they are large and
# binary, so Git would hash and compress them on every change while the viewer can only report them.
*.png
*.png.import
*.jpg
*.jpg.import
*.jpeg
*.jpeg.import
*.webp
*.webp.import
*.gif
*.gif.import
*.bmp
*.bmp.import
*.tga
*.tga.import
*.svg
*.svg.import
*.dds
*.dds.import
*.ktx
*.ktx.import
*.ktx2
*.ktx2.import
*.exr
*.exr.import
*.hdr
*.hdr.import
*.mp4
*.mp4.import
*.mov
*.mov.import
*.webm
*.webm.import
*.ogv
*.ogv.import
*.avi
*.avi.import
*.mkv
*.mkv.import
*.m4v
*.m4v.import
*.mpeg
*.mpeg.import
*.mpg
*.mpg.import
*.wmv
*.wmv.import
*.flv
*.flv.import
*.m2ts
*.m2ts.import
*.ts
*.ts.import

# 3D models and interchange formats, plus the `.import` sidecars Godot writes next to them
*.fbx
*.fbx.import
*.gltf
*.gltf.import
*.glb
*.glb.import
*.obj
*.obj.import
*.mtl
*.dae
*.dae.import
*.blend
*.blend.import
*.blend1
*.blend2
*.3ds
*.max
*.ma
*.mb
*.c4d
*.lxo
*.lwo
*.lws
*.stl
*.ply
*.3mf
*.amf
*.x3d
*.wrl
*.smd
*.md5mesh
*.md5anim
*.pc2
*.bvh
*.usd
*.usda
*.usdc
*.usdz
*.abc

# Volume, point cloud, and photogrammetry data
*.vdb
*.bgeo
*.bgeo.sc
*.las
*.laz
*.e57

# DCC and CAD project files
*.hip
*.hiplc
*.ztl
*.zpr
*.sbs
*.sbsar
*.skp
*.step
*.stp
*.iges
*.igs
"""

const MANDATORY_EXCLUDE_RULES := """
.git/
.godot/
.dependency/
"""

## Workspace ignore files whose lines join the built-in blocks above.
const WORKSPACE_IGNORE_FILES: Array[String] = [".gitignore", ".cursorignore", ".agentignore", ".aiignore"]

## Every ignore rule, in apply order. Rebuilt from the current workspace root by
## [method refresh_ignore_rules] on startup and on every workspace switch.
static var ignore_rules: Array[String] = []


static func _static_init() -> void:
	# Rules follow the workspace root, so rebuild them whenever it is switched.
	gdf.events.workspace_change_ready.connect(on_workspace_change_ready)
	refresh_ignore_rules()
	pass


## Reloads the rule list after a workspace switch.
static func on_workspace_change_ready(_path: String) -> void:
	refresh_ignore_rules()
	pass


## Rebuilds [member ignore_rules] from the built-in blocks and the current workspace root.
static func refresh_ignore_rules() -> void:
	var rules: Array[String] = []
	append_rule_lines(rules, COMMON_EXCLUDE_RULES)
	append_rule_lines(rules, LARGE_FILE_EXCLUDE_RULES)
	append_rule_lines(rules, MEDIA_EXCLUDE_RULES)
	append_rule_lines(rules, MANDATORY_EXCLUDE_RULES)
	for file_name in WORKSPACE_IGNORE_FILES:
		append_rule_lines(rules, FileUtils.read_file_to_string(Workspace.resolve_workspace_path(file_name)))
	# The active data folder plus the default one, so a folder written by another launch mode is skipped too.
	append_rule_lines(rules, Workspace.data_dir + "/")
	append_rule_lines(rules, Workspace.DEFAULT_DATA_DIR_NAME + "/")
	ignore_rules = rules
	pass


## Appends the trimmed, non-empty, not-yet-present lines of one rule block or ignore file.
static func append_rule_lines(rules: Array[String], text: String) -> void:
	for line in text.split(FileUtils.NEWLINE_LF):
		var rule := line.strip_edges()
		if not rule.is_empty() and not rules.has(rule):
			rules.append(rule)
	pass
