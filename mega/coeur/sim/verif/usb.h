// usb.h : souris ou clavier USB low-speed (1,5 Mbit/s), simules au niveau des fils D+ / D-, d'apres souris_dev de coeurs/tb_souris.v. pas() : un cycle de 48 MHz (32 par bit).
#pragma once
#include <vector>
#include <deque>
#include <cstdio>
struct Usb {
    typedef unsigned char u8; typedef std::vector<u8> Paquet;
    bool souris; bool branche = true; int dp = 0, dm = 1;                         // niveaux vus par l'hote
    std::deque<Paquet> rapports; int adresse = 0, nouvelle = -1, config = 0; bool tog = false, ctog = true; int etape = 0;   // etape : 0 rien, 1 donnees IN, 2 statut IN, 3 statut OUT, 4 STALL
    Paquet cin; size_t coff = 0, creq = 0; int attend = 0; size_t envoye = 0; Paquet setup; int jeton = 0; long resets = 0, setups = 0, acks = 0, faux = 0;
    // reception
    bool rx = false; int ph = 0, prec = 1, uns = 0, nb = 0, se0 = 0, jcal = 0; u8 sh = 0; Paquet pk; bool sync = false, err = false;
    // emission : 0 K, 1 J, 2 SE0
    std::vector<int> tx; size_t ti = 0; int tph = 0, retard = 0;
    explicit Usb(bool s) : souris(s) {}
    static int crc5(int d) { int c = 0x1F; for (int j = 0; j < 11; j++) c = ((d >> j ^ c >> 4) & 1) ? ((c << 1 & 31) ^ 5) : (c << 1 & 31); return c; }
    static int crc16(const Paquet &p, size_t a) { int c = 0xFFFF; for (size_t i = a; i < p.size(); i++) for (int j = 0; j < 8; j++) c = ((p[i] >> j ^ c >> 15) & 1) ? ((c << 1 & 0xFFFF) ^ 0x8005) : (c << 1 & 0xFFFF); return c; }
    static u8 inv(int v) { u8 r = 0; for (int i = 0; i < 8; i++) r |= (v >> i & 1) << (7 - i); return r; }
    void emet(const Paquet &p) { tx.clear(); int l = 1, u = 0; auto bit = [&](int b) { if (!b) { l ^= 1; u = 0; } else u++; tx.push_back(l); if (u == 6) { l ^= 1; u = 0; tx.push_back(l); } };
        for (int j = 0; j < 8; j++) bit(0x80 >> j & 1); for (u8 o : p) for (int j = 0; j < 8; j++) bit(o >> j & 1); tx.push_back(2); tx.push_back(2); tx.push_back(1); ti = 0; tph = 0; retard = 64; }
    void poignee(u8 pid) { emet({pid}); }
    void donnees(bool un, const Paquet &d) { Paquet p{(u8)(un ? 0x4B : 0xC3)}; p.insert(p.end(), d.begin(), d.end()); int c = ~crc16(p, 1) & 0xFFFF; p.push_back(inv(c >> 8)); p.push_back(inv(c & 255)); emet(p); }
    void requete() { const Paquet &s = setup; size_t w = s[6] | s[7] << 8; setups++; ctog = true; coff = 0; creq = w; cin.clear();
        const u8 pr = souris ? 2 : 1, n = souris ? 50 : 63;
        if (s[0] == 0x80 && s[1] == 6 && s[3] == 1) { cin = {18, 1, 0x10, 1, 0, 0, 0, 8, 0x6D, 4, (u8)(souris ? 0x77 : 0x16), 0xC0, 0, 1, 1, 2, 0, 1}; etape = 1; }
        else if (s[0] == 0x80 && s[1] == 6 && s[3] == 2) { cin = {9, 2, 34, 0, 1, 1, 0, 0xA0, 50, 9, 4, 0, 0, 1, 3, 1, pr, 0, 9, 0x21, 0x11, 1, 0, 1, 0x22, n, 0, 7, 5, 0x81, 3, 8, 0, 10}; etape = 1; }
        else if (s[0] == 0 && s[1] == 5) { nouvelle = s[2] & 127; etape = 2; } else if (s[0] == 0 && s[1] == 9) { config = s[2]; tog = false; etape = 2; }
        else if (s[0] == 0x21 && (s[1] == 0x0A || s[1] == 0x0B)) etape = 2; else etape = 4;
        if (cin.size() > w) cin.resize(w); }
    void recu() {
        if (pk.empty() || err || (pk[0] & 15) != (~pk[0] >> 4 & 15)) { faux++; attend = 0; return; }
        u8 pid = pk[0];
        if (attend) { int a = attend; attend = 0; if (pid == 0xD2) { acks++;
                if (a == 1) { coff += envoye; ctog = !ctog; if (envoye < 8 || (coff >= cin.size() && cin.size() >= creq)) etape = 3; } else if (a == 2) { if (nouvelle >= 0) { adresse = nouvelle; nouvelle = -1; } etape = 0; }
                else { tog = !tog; if (!rapports.empty()) rapports.pop_front(); } return; } }
        if (pid == 0xE1 || pid == 0x69 || pid == 0x2D) { jeton = 0; if (pk.size() != 3) return; int v = pk[1] | (pk[2] & 7) << 8; if ((inv(pk[2]) & 31) != (~crc5(v) & 31)) { faux++; return; }
            if ((v & 127) != adresse) return; int ep = v >> 7; if (pid != 0x69) { jeton = pid; return; }
            if (ep == 0) { if (etape == 1) { envoye = cin.size() - coff; if (envoye > 8) envoye = 8; attend = 1; donnees(ctog, Paquet(cin.begin() + coff, cin.begin() + coff + envoye)); } else if (etape == 2) { attend = 2; donnees(true, {}); } else poignee(0x1E); }
            else if (!config || ep != 1) poignee(0x1E); else if (rapports.empty()) poignee(0x5A); else { attend = 3; donnees(tog, rapports.front()); } return; }
        if ((pid == 0xC3 || pid == 0x4B) && jeton) { bool ok = pk.size() >= 3 && crc16(pk, 1) == 0x800D; int j = jeton; jeton = 0; if (!ok) { faux++; return; }
            if (j == 0x2D && pk.size() == 11) { setup.assign(pk.begin() + 1, pk.begin() + 9); requete(); } else if (etape == 3) etape = 0; poignee(0xD2); } }
    void pas(bool oe, int hp, int hm) {
        int p, m; if (oe) { p = hp; m = hm; retard = 64; /* l'hote tient encore la ligne : on repond 2 bits apres qu'il l'a rendue */ }
        else if (!tx.empty() && retard == 0) { int s = tx[ti]; p = s == 0; m = s == 1; if (++tph == 32) { tph = 0; if (++ti == tx.size()) tx.clear(); } } else { if (retard) retard--; p = 0; m = branche; }
        dp = p; dm = m; if (!oe) { rx = false; se0 = 0; prec = 1; return; }                       // on n'ecoute que l'hote
        bool z = !p && !m, j = !p && m;                                           // J low-speed : D- haut
        if (z) { if (rx) { rx = false; if (nb) err = true; if (sync) recu(); } if (++se0 == 121) { resets++; adresse = config = 0; nouvelle = -1; etape = attend = 0; tog = false; } prec = 1; jcal = 1; return; }
        se0 = 0; if (!rx) { if (!j && prec == 1) { rx = true; sync = false; err = false; pk.clear(); uns = nb = 0; sh = 0; ph = 15; jcal = 0; prec = 1; } else { prec = j; return; } }
        if ((int)j != jcal) { jcal = j; ph = 15; }                                // front : on se recale au milieu du bit
        if (ph-- == 0) { ph = 31; int b = (int)j == prec; prec = j; if (uns == 6) { if (b) err = true; uns = 0; return; } uns = b ? uns + 1 : 0; sh = sh >> 1 | b << 7;
            if (++nb == 8) { nb = 0; if (!sync) { sync = true; if (sh != 0x80) err = true; } else pk.push_back(sh); } } }
    // ---- gestes ----
    void bouge(int b, int dx, int dy, int n) { while (n-- > 0) rapports.push_back({(u8)b, (u8)dx, (u8)dy}); }
    void touche(u8 mod, u8 k) { rapports.push_back({mod, 0, k, 0, 0, 0, 0, 0}); rapports.push_back({0, 0, 0, 0, 0, 0, 0, 0}); }
    void texte(const char *s) { for (; *s; s++) { int c = *s; u8 m = 0, k = 0; if (c >= 'A' && c <= 'Z') { m = 2; c += 32; }     // clavier AZERTY, positions physiques
            if (c >= 'a' && c <= 'z') k = c == 'a' ? 0x14 : c == 'q' ? 0x04 : c == 'z' ? 0x1A : c == 'w' ? 0x1D : c == 'm' ? 0x33 : 4 + c - 'a'; else if (c >= '1' && c <= '9') { m = 2; k = 0x1E + c - '1'; } else if (c == '0') { m = 2; k = 0x27; }
            else if (c == ' ') k = 0x2C; else if (c == '\r') k = 0x28; else if (c == '.') { m = 2; k = 0x36; } else if (c == '-') k = 0x23; if (k) touche(m, k); } }
};
