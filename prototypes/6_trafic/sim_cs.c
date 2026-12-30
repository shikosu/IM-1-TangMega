// Simulateur de hierarchie memoire, rejoue une trace de rafales du GPU (py/trace.py). Temps en cycles de clk_core (74,25 MHz).
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
typedef struct { int dem, ack, last; unsigned addr; int len; short we, genre; unsigned tb, zb, tw; unsigned char m[64]; } Req;   // m[k] : masque du mot k (2 bits, 1 = non ecrit)
static Req *R; static int N; static int t_fin, t_deb;
// ---- parametres ----
static double P(int c, char **v, const char *k, double d) { size_t n = strlen(k); for (int i = 2; i < c; i++) if (!strncmp(v[i], k, n) && v[i][n] == '=') return atof(v[i] + n + 1); return d; }
// ---- DDR3 : ordre strict, page ouverte par banque, rafraichissement, balayage injecte ----
static double UC, L, MISS, MISSW, TREF, d_free, next_ref, next_scan; static int BW, SCAN, WQ; static int lo[8]; static long n_rd, n_wr, n_pm; static unsigned scan_a;
static double srvm(double t, unsigned beat, double ms) {                    // une commande (un paquet de BW octets) ; rend la fin de service
    unsigned pg = beat / (4096 / BW), b = pg & 7, r = pg >> 3;  // page de 4 Kio, 8 banques tournantes
    if (d_free < t) d_free = t;
    if (lo[b] != (int)r) { lo[b] = r; d_free += ms * UC; n_pm++; }
    d_free += UC; return d_free;
}
static double srv(double t, unsigned beat) { return srvm(t, beat, MISS); }
static void fond(double t) {                                    // rafraichissement et balayage jusqu'a t
    for (;;) {
        double n = next_ref < next_scan ? next_ref : next_scan; if (n > t) return;
        if (n == next_ref) { if (d_free < n) d_free = n; d_free += TREF * UC; for (int i = 0; i < 8; i++) lo[i] = -1; next_ref += 579; }
        else { if (SCAN) for (int i = 0; i < 2560 / BW; i++) srv(n, (0x700000 + scan_a + i * BW) / BW); scan_a = (scan_a + 2560) % 1843200; next_scan += 1650; }
    }
}
static int XB;                                                  // paquets par ligne de cache
static double lire(double t, unsigned line) { fond(t); double e = 0; for (int i = 0; i < XB; i++) { e = srv(t, line * XB + i); n_rd++; } return e + L; }
static double ecrire(double t, unsigned line) { fond(t); for (int i = 0; i < XB; i++) { srvm(t, line * XB + i, MISSW); n_wr++; } return d_free - t; }   // rend le retard de la file
// ---- cache : ecriture differee, sans lecture a l'ecriture (masques par demi-mot) ----
typedef unsigned __int128 M; typedef struct { unsigned tag; int v; double ready; int full; M d; long lru; } Ln;    // d : demi-mots ecrits (128 max pour 256 octets)
typedef struct { int sets, ways; Ln *l; long acc, hit, wb, partial; } Ca;
static Ca C[2]; static int LB, HW; static long clk_lru; static double wstall;
static void mk(Ca *c, int kb, int ways) { if (kb <= 0) { c->sets = 0; return; } c->ways = ways; c->sets = kb * 1024 / LB / ways; c->l = calloc(c->sets * ways, sizeof(Ln)); }
static double ecr_m(double t, unsigned line, M d) { fond(t); int h = 8 * sizeof(int); (void)h; for (int i = 0; i < XB; i++) { int nb = BW / 2; M m = ((((M)1 << (nb - 1)) << 1) - 1) << (i * nb); if (XB == 1 || (d & m)) { srvm(t, line * XB + i, MISSW); n_wr++; } } return d_free - t; }
static double stall_wq(double t, double q) { double lim = WQ * UC; return q > lim ? t + (q - lim) : t; }   // file d'ecriture pleine : on attend
static Ln *cherche(Ca *c, unsigned line) { Ln *s = c->l + (line % c->sets) * c->ways; for (int i = 0; i < c->ways; i++) if (s[i].v && s[i].tag == line) { s[i].lru = ++clk_lru; return &s[i]; } return 0; }
static Ln *alloue(Ca *c, unsigned line, double *t) {
    Ln *s = c->l + (line % c->sets) * c->ways, *b = s;
    for (int i = 0; i < c->ways; i++) { if (!s[i].v) { b = &s[i]; break; } if (s[i].lru < b->lru) b = &s[i]; }
    if (b->v && b->ready > *t) *t = b->ready;                   // ligne en attente de son remplissage : on ne peut pas la jeter
    if (b->v && b->d) { c->wb++; double q = ecr_m(*t, b->tag, b->d); *t = stall_wq(*t, q); }
    b->v = 1; b->tag = line; b->d = 0; b->full = 0; b->ready = 0; b->lru = ++clk_lru; return b;
}
static unsigned tuile(unsigned a16, unsigned base, unsigned tw, int tx, int ty) {   // adresse A16 dans un plan de largeur tw, range par tuiles tx x ty pixels
    unsigned o = (a16 - base) & 0x3FFFFF; if (!tw || o > 1600000) return a16; unsigned x = o % tw, y = o / tw;
    unsigned tl = (tw + tx - 1) / tx; return ((y / ty) * tl + x / tx) * tx * ty + (y % ty) * tx + x % tx + base;
}
int main(int c, char **v) {
    FILE *f = fopen(v[1], "rb"); int h[3]; fread(h, 4, 3, f); N = h[0]; t_deb = h[1]; t_fin = h[2]; R = malloc(N * sizeof(Req)); fread(R, sizeof(Req), N, f); fclose(f);
    int kb = P(c, v, "kb", 16), kbz = P(c, v, "kbz", 0), ways = P(c, v, "ways", 2), pf = P(c, v, "pf", 1), fill = P(c, v, "fill", 1), tl = P(c, v, "tuile", 0), zb_int = P(c, v, "zbsram", 0), fast0 = P(c, v, "efface", 0);
    LB = P(c, v, "lb", 32); BW = P(c, v, "bw", 32); L = P(c, v, "L", 25); UC = 74.25 / P(c, v, "umhz", 100); MISS = P(c, v, "miss", 12); MISSW = P(c, v, "missw", MISS); TREF = P(c, v, "tref", 50); SCAN = P(c, v, "scan", 1); WQ = P(c, v, "wq", 32);
    HW = LB / 2; XB = LB / BW; if (XB < 1) XB = 1; double HIT = P(c, v, "hit", 3), PL = P(c, v, "pl", 2); int TOT = P(c, v, "tot", 1); int bloc = P(c, v, "bloc", 0); int WL = LB / 4;
    for (int i = 0; i < 8; i++) lo[i] = -1; next_ref = 300; next_scan = 100;
    mk(&C[0], kb, ways); mk(&C[1], kbz, ways);
    static unsigned char eff[1 << 20];                          // lignes effacees (option efface)
    double tack = 0, tlast = 0, port = 0, look = 0, tr = 0, rd_end = 0; long rmiss = 0, rlines = 0, nst = 0; double st_read = 0; double gw[16] = {0}; unsigned zprev = 0; int stride = 0; double sp_dem[4] = {0}; 
    for (int i = 0; i < N; i++) {
        Req *q = &R[i]; Req *p = i ? &R[i - 1] : 0;
        if (!p) tr = q->dem - t_deb;
        else { int dep = !p->we && q->dem > p->last - 3; tr = dep ? tlast + (q->dem - p->last) : tack + (q->dem - p->ack); }
        int z = (q->genre == 0 || q->genre == 3 || q->genre == 5), col = (q->genre == 1 || q->genre == 2);
        double t0 = tr;
        if (q->genre == 0 || (q->genre == 1 && (!p || p->genre != 0)) || (q->genre == 2 && p && p->genre != 0 && p->genre != 1 && p->genre != 2)) { sp_dem[1] = sp_dem[0]; sp_dem[0] = tr; }
        Ca *K = (z && kbz > 0) ? &C[1] : &C[0];
        double ta = tr > port ? tr : port; if (q->we && rd_end > ta) ta = rd_end;                                       // une ecriture attend la fin des lectures d'avant
        tack = ta + 1;
        if (zb_int && z) { tlast = ta + q->len; port = tlast; if (!q->we) rd_end = tlast; if (q->genre == 5) { tlast = ta + 2; port = tlast; } goto fin; }           // plan Z en BSRAM
        if (fill && (q->genre == 4 || q->genre == 5 || q->genre == 6)) {                                              // ecriture constante : lignes entieres, sans passer par le port de 32 bits
            unsigned a = q->addr, e = a + q->len; double t = ta;
            for (unsigned l = a / WL; l <= (e - 1) / WL; l++) {
                if (look < t) look = t; look += 1; Ln *x = K->sets ? cherche(K, l) : 0; int ent = l * WL >= a && (l + 1) * WL <= e;
                if (fast0 && ent && q->genre != 6) { eff[l & 0xFFFFF] = 1; look -= 31. / 32; if (x) x->v = 0; continue; }
                eff[l & 0xFFFFF] = 0;
                if (ent || !K->sets) { if (x) x->v = 0; double d = ecrire(look, l); look = stall_wq(look, d); } else { if (!x) x = alloue(K, l, &look); x->d |= 1; }
            }
            port = look; tlast = look; goto fin;
        }
        { unsigned a = q->addr; int n = q->len; double t = ta, dt = q->we ? ta : ta + HIT; int k = 0; 
          if (dt < port) dt = port;
          while (k < n) {
            unsigned w = a + k, line; int m = WL - (w % WL); if (tl && (z || col)) { unsigned b = z ? q->zb : q->tb; line = tuile(w * 2, b, q->tw, tl == 1 ? 4 : 8, tl == 1 ? 4 : 2) / (2 * WL); int xx = ((w * 2 - b) & 0x3FFFFF) % q->tw; int tx = tl == 1 ? 4 : 8; m = (tx - xx % tx + 1) / 2; if (m < 1) m = 1; }
            else line = w / WL; if (m > n - k) m = n - k;
            if (q->we) {
                M d = 0; for (int j = 0; j < m; j++) { int s = (w + j) % WL; if (!(q->m[k + j] & 1)) d |= (M)1 << (2 * s); if (!(q->m[k + j] & 2)) d |= (M)2 << (2 * s); }
                double tw = dt + m;                             // le paquet part quand ses mots sont la
                if (d) {
                    if (!K->sets) { double qd = ecrire(tw, line); double t2 = stall_wq(tw, qd); dt += t2 - tw; }      // sans cache : regroupement seul
                    else { K->acc++; if (look < tw) look = tw; double l0 = look; Ln *x = cherche(K, line); if (x) K->hit++; else { x = alloue(K, line, &look); if (eff[line & 0xFFFFF]) { eff[line & 0xFFFFF] = 0; x->full = 1; } } x->d |= d; look += PL; if (look - tw > 8) { dt += look - tw - 8; } (void)l0; }
                }
                dt += m;
            } else {
                rlines++; double av;
                if (!K->sets) { if (look < t) look = t; av = lire(look, line); if (bloc) t = av; rmiss++; look += PL; }
                else { if (look < t) look = t; K->acc++; Ln *x = cherche(K, line);
                    if (x && x->full) { K->hit++; av = x->ready; }
                    else if (eff[line & 0xFFFFF] && !x) { eff[line & 0xFFFFF] = 0; x = alloue(K, line, &look); x->full = 1; x->ready = 0; av = look; K->hit++; x->d = 1; }
                    else { if (x) K->partial++; else x = alloue(K, line, &look); rmiss++; double ti = look;
                        if (pf == 3 && (q->genre <= 1)) { double hh = sp_dem[1] > 0 ? sp_dem[1] : ti; if (hh < ti) ti = hh; }     // indice : demande faite au debut de la travee precedente
                        x->ready = pf == 4 ? ti : lire(ti, line); x->full = 1; av = x->ready; if (bloc) t = av; }
                    look += PL; }
                if (TOT && XB > 1 && av > 0) { double a2 = av - (XB - 1 - (int)((w % WL) + m - 1) / (BW / 4)) * UC; if (a2 < av) av = a2; } av += HIT; if (av > dt) { st_read += av - dt; dt = av; nst++; } dt += m;
            }
            k += m;
          }
          tlast = dt; port = dt; if (!q->we) rd_end = dt;
          if (pf == 2 && !q->we && K->sets && (q->genre == 0 || q->genre == 1 || q->genre == 9 || q->genre == 10)) {     // prechargement de la rangee suivante (pas appris)
            static unsigned pa[16]; int g = q->genre; int s = (int)(q->addr - pa[g]); if (abs(s) > 4 && abs(s) < 1300) { double lk = look; for (unsigned l = (q->addr + s) / WL; l <= (q->addr + s + n - 1) / WL; l++) { Ln *x = cherche(K, l); if (!x || !x->full) { if (!x) x = alloue(K, l, &lk); x->ready = lire(lk, l); x->full = 1; } lk += 1; } }
            pa[g] = q->addr; }
        }
fin:    gw[q->genre & 15] += tlast - t0;
    }
    double tot = tlast + (t_fin - R[N - 1].last); if (tot < t_fin - t_deb) tot = tot;
    long acc = C[0].acc + C[1].acc, hit = C[0].hit + C[1].hit;
    printf("%.0f %.4f %ld %ld %ld %ld %.0f %ld\n", tot, acc ? (double)hit / acc : 0., rlines, rmiss, n_rd, n_wr, st_read, n_pm);
    if (P(c, v, "det", 0)) for (int g = 0; g < 16; g++) if (gw[g] > 0) printf("  genre %d : %.0f\n", g, gw[g]);
    return 0;
}
