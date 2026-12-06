param([string]$Qrun = 'C:\lscc\radiant\2026.1\questasim\win64\qrun.exe')
$ErrorActionPreference = 'Stop'
$fpgaRoot = Split-Path $PSScriptRoot -Parent
& (Join-Path $fpgaRoot 'tools/generate_maps.ps1') -Check
$outputDir = Join-Path $fpgaRoot 'sim/tile_maps'
New-Item -ItemType Directory -Force -Path $outputDir | Out-Null
Push-Location $outputDir
try {
    $rtlSources = @(Get-ChildItem ../../rtl -Filter *.sv | ForEach-Object { $_.FullName })
    foreach ($top in @('tb_tile_map', 'tb_sprite_pipeline', 'tb_checkpoint_arches', 'tb_vga_timing', 'tb_fpga_top')) {
        & $Qrun -batch -sv -L ovi_iCE40UP -top $top @rtlSources ../../tb/pixel_pll_model.sv "../../tb/$top.sv" -do 'onbreak {quit -code 1}; onerror {quit -code 1}; run -all; quit -f' 2>&1 | Tee-Object -Variable simulationOutput
        if ($LASTEXITCODE -ne 0 -or $simulationOutput -match '\*\* (Fatal|Error):|Errors:\s*[1-9]' -or !($simulationOutput -match 'PASS:')) {
            throw "$top failed (exit $LASTEXITCODE); inspect simulator output"
        }
    }
} finally {
    Pop-Location
}
