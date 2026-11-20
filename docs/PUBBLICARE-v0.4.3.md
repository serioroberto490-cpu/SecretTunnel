# Pubblicare la pre-release privata v0.4.3

1. Includi le modifiche ai sorgenti e i nuovi file in un commit
   `V0.4.3 — diagnostica persistente check mix`, poi fai push.
   I pacchetti in `dist/`, i build, le chiavi e i dati utente non vanno su Git.
2. In [New release](https://github.com/serioroberto490-cpu/SecretTunnel/releases/new)
   verifica il badge **Private**. Crea `v0.4.3` sul nuovo commit
   (versione app `0.4.3+8`), non su un commit precedente.
3. Titolo: **Tunnel 0.4.3 build 8 — diagnostica check mix**. Copia
   `NOTE-RELEASE-v0.4.3.md` e seleziona **This is a pre-release**.
4. Allega da `dist/releases/v0.4.3/` il setup, l'APK, i due ZIP, le istruzioni,
   `SHA256SUMS-0.4.3-build8.txt` e, se desiderati, i singoli `.sha256`.
5. Pubblica. Dal telefono autenticato scarica l'APK negli **Assets**.

Se il tag esiste già, non sostituirlo. Il push dei sorgenti non carica i binari.
