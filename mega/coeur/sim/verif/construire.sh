#!/bin/bash
# construire.sh <dossier> : fabrique <dossier>/machine (Verilator 5 et g++). A lancer dans un dossier qui contient font_ref.hex, monitor_uart.hex et monitor_ext.hex (copies par ce script).
V=$(cd "$(dirname "$0")" && pwd); M=$V/../../..; D=$1; [ -n "$D" ] || { echo "usage : construire.sh <dossier>"; exit 2; }; mkdir -p "$D"; cd "$D" || exit 1
bash "$M/outils/sources.sh" src && cp src/*.hex . || exit 1
verilator --cc --exe --build -j 2 --Mdir obj -O3 -CFLAGS "-O3 -march=native -Wno-misleading-indentation -Wno-error" ${THREADS:+--threads $THREADS} --x-assign fast --x-initial fast --noassert --no-timing -Wno-fatal -Wno-lint -Wno-style -Wno-MULTIDRIVEN -Wno-COMBDLY -Wno-BLKANDNBLK \
  --timescale 1ns/1ps -DIM1_SIM -DIM1_DDR --top-module mega_ver ${AUTO:+-GAUTO=$AUTO} -o ../machine src/*.v "$V/mega_ver.v" "$M/mem/sim/ip_modele.v" "$V/machine.cpp" > verilator.log 2>&1 || { grep -E "%Error|error:" verilator.log | head -20; exit 1; }
ls -la machine
