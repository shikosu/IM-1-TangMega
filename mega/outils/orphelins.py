#!/usr/bin/env python3
"""orphelins.py <disque ou image FAT32> [fichier de reference] : d'ou viennent les clusters orphelins d'une carte SD ou d'une cle ? LECTURE SEULE.

Un cluster orphelin est marque « occupe » dans la FAT, mais aucun fichier ni dossier ne passe par lui. L'outil parcourt toute l'arborescence, puis pour
chaque chaine orpheline donne : ses numeros, ses 16 premiers octets, l'entree EFFACEE qui commencait la (s'il en reste une), et si son contenu est un
morceau du fichier de reference. Il montre aussi les clusters de ESSAI.BIN et RETOUR.BIN, et compare les deux copies de la FAT.
Mac : DEV=$(diskutil info /Volumes/NOM | awk '/Device Node/ {print $3}') ; diskutil unmount "$DEV" ; sudo python3 mega/outils/orphelins.py "$DEV" ~/essai.bin ; diskutil mount "$DEV"
     (macOS refuse de lire directement un disque monte ; ne pas l'ejecter, il disparaitrait)
Seuls les noms ESSAI.BIN, RETOUR.BIN et ceux lies a un orphelin sont affiches. Image avec MBR : la 1re partition est prise.
"""
import errno, os, struct, sys


def main():
    try: fd = os.open(sys.argv[1], os.O_RDONLY)
    except OSError as e:
        if e.errno == errno.EBUSY: raise SystemExit(f'{sys.argv[1]} est monte, macOS refuse sa lecture directe : « diskutil unmount {sys.argv[1]} » (ne pas ejecter), puis relancer')
        raise SystemExit(f'{sys.argv[1]} : {e.strerror}')
    ref = open(sys.argv[2], 'rb').read() if len(sys.argv) > 2 else b''

    def lire(lba, n):                                   # n secteurs entiers (un disque brut n'accepte que cela), par morceaux de 1 Mo
        d = b''
        while n:
            k = min(n, 2048); b = os.pread(fd, k * 512, lba * 512)
            if len(b) != k * 512: raise SystemExit(f'lecture trop courte au secteur {lba}')
            d += b; lba += k; n -= k
        return d

    dep = 0; b = lire(0, 1)
    if b[82:87] != b'FAT32' and b[446 + 4] in (0x0B, 0x0C): dep = struct.unpack_from('<I', b, 446 + 8)[0]; b = lire(dep, 1)
    if b[82:87] != b'FAT32' or struct.unpack_from('<H', b, 11)[0] != 512: raise SystemExit('pas un FAT32 a secteurs de 512 octets')
    spc, rsv, nfat = b[13], struct.unpack_from('<H', b, 14)[0], b[16]
    tot, fsz, racine = struct.unpack_from('<I', b, 32)[0], struct.unpack_from('<I', b, 36)[0], struct.unpack_from('<I', b, 44)[0]
    dat = rsv + nfat * fsz; ncl = (tot - dat) // spc
    fats = [lire(dep + rsv + k * fsz, fsz) for k in range(nfat)]
    fat = [v & 0x0FFFFFFF for v in struct.unpack_from(f'<{ncl + 2}I', fats[0])]
    print(f'clusters de {spc // 2} Ko, {ncl} clusters, {nfat} FAT', '(copies identiques)' if all(f[:4 * (ncl + 2)] == fats[0][:4 * (ncl + 2)] for f in fats) else '(COPIES DIFFERENTES)')
    clu = lambda c: lire(dep + dat + (c - 2) * spc, spc)
    pris, effaces, vus, fautes = {}, {}, {}, 0

    def chaine(c, nom):
        nonlocal fautes
        l = []
        while 2 <= c < ncl + 2:
            if c in pris: fautes += 1; print(f'CLUSTER CROISE : {c} ({pris[c]} et {nom})'); break
            pris[c] = nom; l.append(c); c = fat[c]
            if c == 0: fautes += 1; print(f'CHAINE COUPEE : {nom} passe par un cluster libre'); break
        return l

    nf = nd = 0; pile = [(racine, '/')]
    while pile:
        c0, nom = pile.pop(); d = b''.join(clu(c) for c in chaine(c0, nom))
        for i in range(0, len(d), 32):
            e = d[i:i + 32]
            if e[0] == 0: break
            if e[11] & 0x0F == 0x0F or (e[11] & 8): continue
            n = e[:8].decode('latin1').rstrip() + ('.' + e[8:11].decode('latin1').rstrip()).rstrip('.')
            c = struct.unpack_from('<H', e, 20)[0] << 16 | struct.unpack_from('<H', e, 26)[0]; t = struct.unpack_from('<I', e, 28)[0]
            if e[0] == 0xE5: effaces.setdefault(c, []).append((nom + '?' + n[1:], t)); continue
            if n in ('.', '..'): continue
            if e[11] & 16: nd += 1; pile.append((c, nom + n + '/')); continue
            nf += 1; l = chaine(c, nom + n)
            if len(l) != -(-t // (spc * 512)): fautes += 1; print(f'TAILLE FAUSSE : {nom + n}, {t} octets, {len(l)} clusters')
            if nom == '/' and n in ('ESSAI.BIN', 'RETOUR.BIN'): vus[n] = l
    print(f'{nf} fichiers, {nd} dossiers, {fautes} faute(s) dans leurs chaines')
    for n, l in sorted(vus.items()): print(f'{n} : clusters', ' '.join(map(str, l)))
    orph = [c for c in range(2, ncl + 2) if fat[c] and fat[c] != 0x0FFFFFF7 and c not in pris]
    print(f'{len(orph)} cluster(s) orphelin(s)'); suivis = {fat[c] for c in orph}
    morceaux = [ref[i:i + spc * 512] for i in range(0, len(ref), spc * 512)]
    for c in [c for c in orph if c not in suivis] or orph[:1]:
        l = []
        while 2 <= c < ncl + 2 and c in orph and c not in l: l.append(c); c = fat[c]
        print(f'- chaine de {len(l)} : {" ".join(map(str, l[:12]))}{" ..." if len(l) > 12 else ""}')
        for n, t in effaces.get(l[0], []): print(f'    entree effacee qui commencait ici : {n}, {t} octets')
        for c in l[:12]:
            d = clu(c); q = [k for k, m in enumerate(morceaux) if d[:len(m)] == m]
            print(f'    {c} : {d[:16].hex(" ")}  |{"".join(chr(x) if 32 <= x < 127 else "." for x in d[:16])}|', 'tout a zero' if not any(d) else '', f'= morceau {q[0]} du fichier de reference' if q else '')


main()
