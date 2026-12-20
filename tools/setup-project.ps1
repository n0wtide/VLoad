$ErrorActionPreference = 'Stop'
$target = Join-Path $PSScriptRoot '../build/project-map'
New-Item -ItemType Directory -Force -Path $target | Out-Null
npm.cmd install --prefix $target --no-save --ignore-scripts --no-fund --no-audit --fetch-timeout=1800000 groma.md-windows-x64@1.0.0 backlog.md-windows-x64@2.0.0 '@groma/scanner-swift@0.2.4' '@groma/scanner-typescript@0.2.8'
if ($LASTEXITCODE) { throw 'Local project tool installation failed.' }
node (Join-Path $PSScriptRoot 'project.mjs') rebuild
if ($LASTEXITCODE) { throw 'Map generation failed.' }
