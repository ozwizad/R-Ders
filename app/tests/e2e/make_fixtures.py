"""Dosya içe aktarma testleri için .sav (R/haven), .xlsx (openpyxl) ve ';' + ondalık virgüllü .csv üretir."""
import subprocess, os
from pathlib import Path


def make(dirp: Path):
    dirp.mkdir(parents=True, exist_ok=True)
    sav = dirp / 'anket.sav'
    r = '''library(haven)
d <- data.frame(
  cinsiyet = labelled(c(1,2,1,2,2,1,1,2,1,2), c("Kadın"=1,"Erkek"=2), label="Cinsiyet"),
  memnuniyet = labelled(c(5,3,4,2,5,1,4,3,4,5), c("Hiç"=1,"Az"=2,"Orta"=3,"Çok"=4,"Çok fazla"=5), label="Memnuniyet düzeyi"),
  puan = c(78.5,62,80.25,55,91,48.5,70,66.5,74,88),
  ad = c("Ayşe","Can","Deniz","Ece","Fatma","Gül","Hakan","Işık","Jale","Kemal"))
write_sav(d, commandArgs(TRUE)[1])
'''
    # Windows Rscript can silently truncate a multiline -e expression.
    subprocess.run(['Rscript', '--vanilla', '-', str(sav)], input=r, encoding='utf-8',
                   check=True, env={**os.environ, 'LC_ALL': 'English_United States.utf8' if os.name == 'nt' else 'C.UTF-8'})
    import openpyxl
    wb = openpyxl.Workbook(); ws = wb.active; ws.title = 'Veri'
    ws.append(['ad', 'yas', 'not1', 'bolum'])
    for i, (a, y, n, b) in enumerate([('Ali', 20, 71.5, 'A'), ('Ayşe', 22, 88, 'B'), ('Cem', 21, 64.25, 'A'), ('Deniz', 23, 90, 'B'), ('Ece', 20, 55, 'A')]):
        ws.append([a, y, n, b])
    xlsx = dirp / 'liste.xlsx'; wb.save(xlsx)
    csv = dirp / 'virgul.csv'
    csv.write_text('ad;not;boy\nAyşe;85,5;1.234,5\n"Ç;ağrı";70;1.000,25\nDeniz;92,75;1.500\n', encoding='utf-8-sig')
    return sav, xlsx, csv
