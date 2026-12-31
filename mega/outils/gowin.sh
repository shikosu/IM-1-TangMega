# gowin.sh : a lire par « . » dans un construire.sh. Lance l'IDE Gowin sur plusieurs placements et ne garde qu'un bitstream dont tous les delais sont tenus.
#   avant : B = dossier de construction (B/src : *.v et *.hex, B/ip : IP), TOP = module du sommet, NOM = nom du bitstream, CST et SDC = contraintes
#   essais = arguments : un numero de placement (0 a 4), suivi de r pour dupliquer les bascules a forte sortance. Sans argument : 3 1 2 4 3r 1r 2r 4r.
#   arret au premier qui tient ; TOUT=1 : les essayer tous. CHEMINS=N : nombre de chemins affiches. Un bitstream aux delais non tenus est renomme *_REFUSE.fs.
G=${GOWIN:-/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA/IDE}; IP=$G/ipcore/DDR3/data/ddr3_1_4code_hs
ip_ddr3() {     # le code de l'IP DDR3 et de PLL_INIT appartient a Gowin : lu dans l'IDE installe, jamais recopie dans le depot
    [ -f "$IP/ddr3_1_4code_hs.v" ] || { echo "IP DDR3 introuvable dans $IP"; exit 2; }
    mkdir -p "$B/ip"; cp "$IP/DDR3_TOP.v" "$IP/gwmc_local_param.v" "$IP/ddr3_1_4code_hs.v" "$G/ipcore/PLL_ADV/data/PLL/pll_init.v" "$1"/ip/*.v "$B/ip/"
}
placements() {
    local n W f tr fs; rm -f "$B/$NOM.fs"
    for n in ${*:-3 1 2 4 3r 1r 2r 4r}; do
        W=$B/p$n; rm -rf "$W/impl"; mkdir -p "$W"; cp "$B"/src/*.hex "$W/"
        { echo "set_device -device_version C GW5AST-LV138PG484AC1/I0"; echo "set_option -verilog_std sysv2017"; echo "set_option -include_path {$B/ip;$B/src}"
          for f in "$B"/ip/ddr3_1_4code_hs.v "$B"/ip/DDR3_TOP.v "$B"/ip/pll_init.v "$B"/src/*.v; do echo "add_file -type verilog {$f}"; done
          echo "add_file -type cst {$CST}"; echo "add_file -type sdc {$SDC}"
          echo "set_option -top_module $TOP"; echo "set_option -output_base_name $NOM"; echo "set_option -timing_driven 1"; echo "set_option -place_option ${n%r}"; echo "set_option -route_option 1"
          [ "$n" != "${n%r}" ] && echo "set_option -replicate_resources 1"
          echo "set_option -gen_text_timing_rpt 1"; echo "set_option -use_cpu_as_gpio 1"; echo "set_option -use_sspi_as_gpio 1"; echo "run all"; } > "$W/e.tcl"
        (cd "$W" && DYLD_FRAMEWORK_PATH=$G/lib DYLD_LIBRARY_PATH=$G/lib "$G/bin/gw_sh" e.tcl > journal.txt 2>&1)
        echo "== placement $n"; grep -E "^ERROR|readmem|Cannot open|EX3988" "$W/journal.txt" | sort -u | head -12
        tr=$W/impl/pnr/$NOM.tr; [ -f "$tr" ] || { echo "ECHEC, voir $W/journal.txt"; tail -5 "$W/journal.txt"; continue; }
        grep -E "Violated Endpoints" "$tr" | head -2; grep -A12 "Max Frequency Summary" "$tr" | grep "MHz"
        grep -A32 "^3.1.1 Setup Paths Table" "$tr" | grep -E "^ +[0-9]+ +-?[0-9.]+ " | head -${CHEMINS:-12}
        grep -E "^ *(Logic|--LUT|Register|BSRAM|DSP|--SSRAM|PLL)" "$W/impl/pnr/$NOM.rpt.txt" | head -8
        fs=$W/impl/pnr/$NOM.fs; [ -f "$fs" ] || { echo "PAS de bitstream, voir $W/journal.txt"; continue; }
        if [ "$(grep -E 'Violated Endpoints' "$tr" | grep -vc ':0$')" = 0 ]; then
            cp "$fs" "$B/$NOM.fs"; echo "TOUS LES DELAIS TENUS. Bitstream : $B/$NOM.fs"; [ -n "$TOUT" ] || return 0; continue; fi
        mv "$fs" "$W/impl/pnr/${NOM}_REFUSE.fs"; echo "delais non tenus : bitstream refuse"
    done
    [ -f "$B/$NOM.fs" ] && return 0; echo "Aucun essai ne tient les delais."; return 1
}
