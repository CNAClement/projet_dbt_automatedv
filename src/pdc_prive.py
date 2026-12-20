
from common import parm_dir, recuperer_parametres, lister_fichiers, traiter_fichier, con, lecture_fichier_config


TABLE_NAME = "raw_pdc_prive"

REQUETE_CTAS = """
    CREATE TABLE raw_pdc_prive AS
    SELECT
        *,
        ? AS MILLESIME,
        ? AS OPERATEUR,
        ? AS FICHIER_SOURCE
    FROM read_csv(
        ?,
        header = ?,
        delim = ?,
        encoding = ?,
        columns = ?
    )
"""

REQUETE_INSERT = """
    INSERT INTO raw_pdc_prive
    SELECT
        *,
        ? AS MILLESIME,
        ? AS OPERATEUR,
        ? AS FICHIER_SOURCE
    FROM read_csv(
        ?,
        header = ?,
        delim = ?,
        encoding = ?,
        columns = ?
    )
"""

config_pdc_prive = lecture_fichier_config(parm_dir / "pdc_prive.json")
dossier_input, dossier_traite, dossier_ko = recuperer_parametres(config_pdc_prive, "pdc_prive_traite", "pdc_prive_ko")
# Inventaire des fichiers
fichiers = lister_fichiers(dossier_input)

print(f"{len(fichiers)} fichier(s) à traiter.")


if fichiers : 
    try:
        for fichier in fichiers:
            traiter_fichier(
                con,
                fichier,
                config_pdc_prive,
                dossier_traite,
                dossier_ko,
                TABLE_NAME,
                REQUETE_CTAS,
                REQUETE_INSERT
            )

    finally:
        con.close()