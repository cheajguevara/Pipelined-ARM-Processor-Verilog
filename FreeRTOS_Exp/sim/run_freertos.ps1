param(
    [ValidateSet('verilator', 'questa')]
    [string]$Simulator = 'verilator',
    [string]$ArmBin = 'C:\Keil_v5\ARM\ARMCC\bin'
)

$ErrorActionPreference = 'Stop'
$root  = Split-Path -Parent $PSScriptRoot
$fw    = Join-Path $root 'firmware'
$rtos  = Join-Path $fw 'freertos'
$build = Join-Path $PSScriptRoot 'build\freertos'
New-Item -ItemType Directory -Force $build | Out-Null

$incs = @(
    '-I', $fw,
    '-I', (Join-Path $rtos 'include'),
    '-I', (Join-Path $rtos 'portable\ARMv4T')
)
$cFiles = @(
    (Join-Path $fw 'main.c'),
    (Join-Path $rtos 'tasks.c'),
    (Join-Path $rtos 'list.c'),
    (Join-Path $rtos 'queue.c'),
    (Join-Path $rtos 'portable\MemMang\heap_4.c'),
    (Join-Path $rtos 'portable\ARMv4T\port.c')
)

Push-Location $build
try {
    & (Join-Path $ArmBin 'armasm.exe') --cpu 4T (Join-Path $fw 'startup.s') -o startup.o
    if ($LASTEXITCODE -ne 0) { throw "armasm startup.s failed" }
    & (Join-Path $ArmBin 'armasm.exe') --cpu 4T (Join-Path $rtos 'portable\ARMv4T\portASM.s') -o portASM.o
    if ($LASTEXITCODE -ne 0) { throw "armasm portASM.s failed" }

    $objs = @('startup.o', 'portASM.o')
    foreach ($cf in $cFiles) {
        $obj = ([IO.Path]::GetFileNameWithoutExtension($cf)) + '.o'
        & (Join-Path $ArmBin 'armcc.exe') --cpu 4T --arm -O1 -c @incs $cf -o $obj
        if ($LASTEXITCODE -ne 0) { throw "armcc $cf failed" }
        $objs += $obj
    }

    & (Join-Path $ArmBin 'armlink.exe') --scatter (Join-Path $fw 'freertos.sct') --entry Reset_Handler --map --list freertos.map @objs -o freertos.axf
    if ($LASTEXITCODE -ne 0) { throw "armlink failed" }
    & (Join-Path $ArmBin 'fromelf.exe') --bin --output freertos.bin freertos.axf
    if ($LASTEXITCODE -ne 0) { throw "fromelf failed" }

    python -c "from pathlib import Path; le='little'; img=Path('freertos.bin').read_bytes(); img=img+b'\x00'*((-len(img))%4); Path('freertos_program.hex').write_text('\n'.join(f'{int.from_bytes(img[i:i+4], le):032b}' for i in range(0, len(img), 4))+'\n')"
    if ($LASTEXITCODE -ne 0) { throw "hex conversion failed" }

    if ($Simulator -eq 'verilator') {
        $rtl  = Get-ChildItem (Join-Path $root 'rtl\*.v') | ForEach-Object { wsl --exec wslpath -u $_.FullName }
        $tb   = wsl --exec wslpath -u (Join-Path $root 'tb\tb_arm_freertos.v')
        $mdir = wsl --exec wslpath -u (Join-Path $build 'obj_dir')
        wsl --cd $build --exec verilator --binary --timing -Wno-fatal --top-module tb_arm_freertos --Mdir $mdir @rtl $tb
        if ($LASTEXITCODE -ne 0) { throw "Verilator build failed" }
        wsl --cd $build --exec "$mdir/Vtb_arm_freertos"
        if ($LASTEXITCODE -ne 0) { throw "Verilator simulation failed" }
    } else {
        $rtl = Get-ChildItem (Join-Path $root 'rtl\*.v') | ForEach-Object { $_.FullName }
        $tb  = Join-Path $root 'tb\tb_arm_freertos.v'
        if (-not (Test-Path 'modelsim.ini')) { vmap -c }
        if (-not (Test-Path 'work')) { vlib work }
        vmap work work
        vlog -work work @rtl $tb
        if ($LASTEXITCODE -ne 0) { throw "vlog failed" }
        vsim -c work.tb_arm_freertos -l freertos-transcript.log -do "onbreak {quit -code 1}; onerror {quit -code 1}; run -all; quit -f"
        if ($LASTEXITCODE -ne 0) { throw "vsim failed" }
    }
} finally {
    Pop-Location
}
