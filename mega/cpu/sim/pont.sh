#!/bin/bash
# pont.sh [graines] : im1m_pont_cpu seul, au hasard (tb_pont_cpu.v), puis 7 fautes volontaires qui doivent toutes etre vues. Environ 1 minute.
S=$(cd "$(dirname "$0")" && pwd); M=$S/../../mem; W=$S/w/p$$; mkdir -p "$W"; N=${1:-4}
c() { iverilog -g2012 -DIM1_SIM $3 -s tb_pont_cpu -o "$W/$1" "$M/afifo.v" "$2" "$S/tb_pont_cpu.v"; }
c bon "$M/pont_cpu.v" || exit 1; c grand "$M/pont_cpu.v" "-Ptb_pont_cpu.LI=11" || exit 1
mut() { python3 - "$M/pont_cpu.v" "$W/$1.v" "$2" "$3" <<'P' && c "$1" "$W/$1.v"
import sys
s=open(sys.argv[1]).read(); assert s.count(sys.argv[3])==1,sys.argv[3]; open(sys.argv[2],'w').write(s.replace(sys.argv[3],sys.argv[4]))
P
}
mut m1 "if (vm[i]) vj[i] <= 1'b1;" ";"
mut m2 "if (pm) begin pval <= 1'b0; pi <= 1'b0; end" ";"
mut m3 "(ecr & h1 & (a[3:0] == g))" "1'b0"
mut m4 "~rvide & ~pi & (st != SERT) & (st != VERIF)" "~rvide & ~pi"
mut m5 "~vj[g] & (va[g] == p)" "(va[g] == p)"
mut m6 "wire         h1  = e1[LE] & (e1[LE-1:0] == p[17:LI]);" "wire h1 = e1[LE] & (e1[LE-2:0] == p[16:LI]);"
mut m7 "vj[vw] <= 1'b0; vw" "vw"
export W; { for g in $(seq 1 "$N"); do echo "bon +graine=$g +n=40000"; done; echo "grand +graine=77 +n=40000"; for m in 1 2 3 4 5 6 7; do echo "m$m +graine=5 +n=40000"; done; } |
  xargs -P 4 -I{} bash -c 'set -- {}; echo "$1 : $(vvp -n $W/$1 $2 $3 | grep -E "^(OK|ECHEC|ERREUR)" | tail -1)"' | sort
