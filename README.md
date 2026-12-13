# End-to-End Automated Data Pipeline & Self-Hosted Data Portal
Mini Project Workshop Sistem Operasi dan Jaringan — Monitoring Kualitas Udara & Log Apache.

## Pembagian Branch
- `main` : Versi stabil (production / auto-pipeline & auto-deploy ke Web Server)
- `dev` : Integrasi seluruh fitur sebelum masuk `main`
- `feature/data-engineer` : Script network check, ingestion API & log, cleaning CSV bertanggal & arsip
- `feature/sysadmin` : Konfigurasi Apache, cron, monitoring resource, permission ketat & backup `rsync` via SSH
- `feature/devops` : Template & Bash HTML generator (`scripts/generate_web.sh`), portal web, Git Hook & tagging versi

## Kontrak Dataset Bersih (CSV)
Script `scripts/generate_web.sh` otomatis mencari 3 file CSV di `data/clean/latest/`, folder tanggal terbaru `data/clean/YYYY-MM-DD/`, atau `/var/www/html/data/`:
- `status.csv` (`kunci,nilai`) — status koneksi, waktu update, kategori udara/CPU, status backup
- `api.csv` (`label,nilai`) — parameter kualitas udara (kolom kedua angka >= 0)
- `log.csv` (`status,jumlah`) — rekap kode status HTTP dari `access.log` Apache (kolom kedua angka >= 0)

## Menjalankan Generator HTML (Bash)
Uji di laptop (output ke folder `web/`):
```bash
WEB_OUT=./web LOG_DIR=./logs bash scripts/generate_web.sh
```
Di server Linux (output langsung ke Apache `/var/www/html`):
```bash
bash scripts/generate_web.sh
```

## Memasang Git Hook & Tagging Versi
1. **Hook `post-merge`** (otomatis jalankan ulang pipeline + generate HTML setiap merge/pull ke `main`):
   ```bash
   bash hooks/install-hooks.sh
   ```
2. **Hook `post-receive`** (untuk bare repo server via `git push`):
   ```bash
   sudo git init --bare -b main /srv/portal.git
   sudo cp hooks/post-receive /srv/portal.git/hooks/post-receive
   sudo chmod +x /srv/portal.git/hooks/post-receive
   ```
3. **Tagging Versi** (setelah merge stabil ke `main`):
   ```bash
   git tag -a v1.0 -m "Rilis versi 1.0 portal kualitas udara"
   git push origin --tags
   ```
