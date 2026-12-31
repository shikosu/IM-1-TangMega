// machine.cpp : l'IM-1 entier (Verilog du portage) simule par Verilator, avec ses appareils.
//   machine -sd image.img -ms N [-tape "ms:texte"]... [-clavier "ms:texte"]... [-souris "ms:bouton,dx,dy,n"]... [-photo ms]... [-sortie prefixe]     (\r = Entree)
//   -tape : par l'UART. -clavier : clavier USB sur le port 1. -souris : souris USB sur le port 2, n rapports identiques. Sans -clavier ni -souris, rien n'est branche.
//   carte SD (SPI, d'apres sd_model_big de coeurs/tb_run_fat.v), UART decode sur la sortie standard, ecran HDMI decode depuis les symboles TMDS -> images PPM.
#include "Vmega_ver.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include <algorithm>
#include "usb.h"
typedef unsigned char u8; typedef unsigned long long u64;
double sc_time_stamp() { return 0; }
struct Carte {                                                       // microSD en SPI, mode 0
    std::vector<u8> m; bool spi = false, idle = true, app = false; int na = 0, bitn = 0, cpos = 0, wm = 0, wc = 0, miso = 1; u8 in = 0, ob = 0xFF, cmd = 0; unsigned arg = 0, wa = 0; std::vector<u8> q; size_t qh = 0;
    int lect = 0, ecr = 0; bool sck0 = false, cs0 = false;
    void p(u8 v) { q.push_back(v); }
    void fait() { if (!spi && cmd != 0) return; p(0xFF);
        switch (cmd) { case 0: spi = idle = true; p(1); break; case 8: p(1); p(0); p(0); p(1); p(0xAA); break; case 55: p(idle); break;
            case 41: if (app) { if (++na >= 3) { idle = false; p(0); } else p(1); } else p(5); break; case 58: p(0); p(0xC0); p(0xFF); p(0x80); p(0); break;
            case 17: p(0); p(0xFF); p(0xFF); p(0xFE); for (int k = 0; k < 512; k++) p((u64)arg * 512 + k < m.size() ? m[(u64)arg * 512 + k] : 0); p(0); p(0); lect++; break;
            case 24: p(0); wa = arg; wm = 1; break; default: p(4); }
        app = cmd == 55; }
    void octet(u8 b) {
        if (wm == 1) { if (b == 0xFE) { wm = 2; wc = 0; } } else if (wm == 2) { if ((u64)wa * 512 + wc < m.size()) m[(u64)wa * 512 + wc] = b; if (++wc == 512) { wm = 3; wc = 0; } }
        else if (wm == 3) { if (++wc == 2) { wm = 0; p(5); ecr++; for (int k = 0; k < 40; k++) p(0); } }
        else if (cpos == 0) { if ((b >> 6) == 1) { cmd = b & 63; cpos = 1; } } else if (cpos <= 4) { arg = arg << 8 | b; cpos++; } else { cpos = 0; fait(); } }
    void pas(bool sck, bool mosi, bool cs) {                         // cs = 1 : choisie
        if (!cs && cs0) { bitn = cpos = 0; q.clear(); qh = 0; ob = 0xFF; miso = 1; wm = 0; }
        if (cs && sck && !sck0) { in = in << 1 | mosi; if (++bitn == 8) { bitn = 0; octet(in); if (qh < q.size()) ob = q[qh++]; else { ob = 0xFF; q.clear(); qh = 0; } } }
        if (cs && !sck && sck0) { miso = ob >> 7; ob = ob << 1 | 1; }
        sck0 = sck; cs0 = cs; }
};
struct Ecran {                                                       // decodage TMDS : jetons de controle (hsync, vsync sur le bleu), pixels, une image par vsync
    std::vector<u8> im, der; int images = 0, larg = 0, haut = 0, x = 0, y = 0, dl = 0, dh = 0, fautes = 0; bool vs = false; Ecran() { im.reserve(1280 * 720 * 3); }
    static int jeton(int s) { switch (s) { case 0x354: return 0; case 0x0AB: return 1; case 0x154: return 2; case 0x2AB: return 3; } return -1; }
    static u8 dec(int s) { int d = s & 255; if (s & 512) d ^= 255; int r = d & 1; for (int i = 1; i < 8; i++) { int b = (d >> i ^ d >> (i - 1)) & 1; if (!(s & 256)) b ^= 1; r |= b << i; } return r; }
    void pas(int r, int g, int b) { int c = jeton(b);
        if (c < 0) { im.push_back(dec(r)); im.push_back(dec(g)); im.push_back(dec(b)); x++; return; }
        if (x) { if (larg && x != larg) fautes++; larg = x; x = 0; y++; }
        bool v = c >> 1; if (v && !vs) { dl = larg; dh = y; der.swap(im); im.clear(); images++; y = 0; larg = 0; } vs = v; }
    bool ecrit(const std::string &n) { if (der.empty() || (int)der.size() != dl * dh * 3) { printf("[ecran : image incomplete %dx%d, %zu octets]\n", dl, dh, der.size()); return false; }
        FILE *f = fopen(n.c_str(), "wb"); if (!f) return false; fprintf(f, "P6\n%d %d\n255\n", dl, dh); fwrite(der.data(), 1, der.size(), f); fclose(f); printf("[ecran : %s, %dx%d, image %d]\n", n.c_str(), dl, dh, images); fflush(stdout); return true; }
};
int main(int argc, char **argv) {
    Verilated::commandArgs(argc, argv); std::string img, sortie = "ecran"; double ms = 100; std::vector<std::pair<double, std::string>> tape, frappe; std::vector<std::pair<double, std::vector<int>>> gestes; Usb clavier(false), souris(true); std::vector<double> photo; Carte sd; Ecran ec;
    for (int i = 1; i + 1 < argc; i++) { std::string o = argv[i]; if (o == "-sd") img = argv[++i]; else if (o == "-ms") ms = atof(argv[++i]); else if (o == "-sortie") sortie = argv[++i]; else if (o == "-photo") photo.push_back(atof(argv[++i]));
        else if (o == "-souris") { double q; int b, dx, dy, k; if (sscanf(argv[++i], "%lf:%d,%d,%d,%d", &q, &b, &dx, &dy, &k) == 5) gestes.push_back({q, {b, dx, dy, k}}); }
        else if (o == "-tape" || o == "-clavier") { std::string s = argv[++i], t; size_t p = s.find(':'); for (size_t k = p + 1; k < s.size(); k++) if (s[k] == '\\' && k + 1 < s.size() && s[k+1] == 'r') { t += '\r'; k++; } else t += s[k]; (o == "-tape" ? tape : frappe).push_back({atof(s.c_str()), t}); } }
    if (!img.empty()) { FILE *f = fopen(img.c_str(), "rb"); if (!f) { printf("pas de %s\n", img.c_str()); return 2; } fseek(f, 0, SEEK_END); sd.m.resize(ftell(f)); rewind(f); if (fread(sd.m.data(), 1, sd.m.size(), f)) {} fclose(f); }
    Vmega_ver *t = new Vmega_ver; t->ok_n = 1; t->btn_rst = 0; t->uart_rx = 1; t->sd_miso = 1; t->usb1_dp_i = t->usb1_dm_i = t->usb2_dp_i = t->usb2_dm_i = 0; t->eval(); t->ok_n = 0; t->eval();
    // horloges en ps : demi-periodes ; 0 clk_sys, 1 clk_core, 2 clk_vid, 3 clk_usb, 4 uclk
    const double h[5] = {19841.27, 6734.007, 6734.007, 10416.667, 5000}; double n[5] = {19841.27, 6734, 8834, 10416, 8300}; CData *c[5] = {&t->clk_sys, &t->clk_core, &t->clk_vid, &t->clk_usb, &t->uclk};
    u64 cy = 0; int rb = -1, rc = 0; u8 rv = 0; int eb = -1, ecn = 0; u8 ev = 0; std::string aem; size_t ip = 0; std::sort(photo.begin(), photo.end()); double vu = 0; int hl = 0;
    for (double T = 0; T < ms * 1e9;) {
        int k = 0; for (int i = 1; i < 5; i++) if (n[i] < n[k]) k = i; T = n[k]; n[k] += h[k]; *c[k] ^= 1; bool m = *c[k];
        if (k == 2 && m) ec.pas(t->tmds_r, t->tmds_g, t->tmds_b);
        if (T > 1e6 && !t->ok_n) t->ok_n = 1;
        t->eval();
        if (k == 3 && m) { if (!frappe.empty()) { clavier.pas(t->usb1_oe, t->usb1_dp_o, t->usb1_dm_o); t->usb1_dp_i = clavier.dp; t->usb1_dm_i = clavier.dm; } if (!gestes.empty()) { souris.pas(t->usb2_oe, t->usb2_dp_o, t->usb2_dm_o); t->usb2_dp_i = souris.dp; t->usb2_dm_i = souris.dm; } }
        if (k == 0 && m) { cy++; sd.pas(t->sd_sck, t->sd_mosi, t->sd_cs); t->sd_miso = sd.miso;
            // UART : 219 cycles par bit
            if (rb < 0) { if (!t->uart_tx) { rb = 0; rc = 219 + 109; rv = 0; } } else if (--rc == 0) { if (rb < 8) { rv |= t->uart_tx << rb; rb++; rc = 219; } else { rb = -1; if (rv != '\r') putchar(rv); fflush(stdout); } }
            if (eb >= 0) { if (--ecn == 0) { ecn = 219; eb++; t->uart_rx = eb < 9 ? ev >> (eb - 1) & 1 : 1; if (eb == 30) eb = -1; } } else if (!aem.empty()) { ev = aem[0]; aem.erase(0, 1); eb = 0; ecn = 219; t->uart_rx = 0; }
            if ((cy & 1023) == 0) { double d = T / 1e9; for (auto &x : tape) if (x.first >= 0 && d >= x.first) { aem += x.second; x.first = -1; }
                for (auto &x : frappe) if (x.first >= 0 && d >= x.first) { clavier.texte(x.second.c_str()); x.first = -1; } for (auto &x : gestes) if (x.first >= 0 && d >= x.first) { souris.bouge(x.second[0], x.second[1], x.second[2], x.second[3]); x.first = -1; }
                while (ip < photo.size() && d >= photo[ip]) { char b[300]; snprintf(b, 300, "%s_%05d.ppm", sortie.c_str(), (int)photo[ip]); ec.ecrit(b); ip++; }
                if (d >= vu + 100) { vu = d; printf("[%.0f ms : pc %04X, %d secteurs lus, %d ecrits, %d images, LED %02X%s, violations %u]\n", d, t->pc, sd.lect, sd.ecr, ec.images, t->leds, t->halted ? ", HALT" : "", t->violations); fflush(stdout); }
                if (t->halted && ++hl > 2000) { printf("[HALT a %.1f ms, pc %04X]\n", d, t->pc); break; } } }
    }
    printf("[USB : clavier %ld requetes, %ld ACK, %ld paquets faux ; souris %ld, %ld, %ld]\n", clavier.setups, clavier.acks, clavier.faux, souris.setups, souris.acks, souris.faux); ec.ecrit(sortie + "_fin.ppm"); if (sd.ecr) { FILE *f = fopen((sortie + "_carte.img").c_str(), "wb"); if (f) { fwrite(sd.m.data(), 1, sd.m.size(), f); fclose(f); } }     // carte modifiee : gardee a cote
    printf("[fin : %d images, %d lignes de mauvaise largeur, %d secteurs lus, violations %u]\n", ec.images, ec.fautes, sd.lect, t->violations); t->final(); return t->violations != 0;
}
