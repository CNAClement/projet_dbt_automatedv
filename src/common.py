import csv
from pathlib import Path

import duckdb


def schema_csv(fichier: Path, config: dict, millesime: str | None) -> tuple[dict[str, str], list[str]]:
    options = config["csv"]
    with fichier.open(encoding=options["encoding"], newline="") as flux:
        entete = next(csv.reader(flux, delimiter=options["delimiter"]), [])
    if entete:
        entete[0] = entete[0].removeprefix("\ufeff")

    colonnes = {col["name"]: col for col in config["columns"]}
    if millesime is not None and "millesime" not in entete:
        colonnes.pop("millesime", None)
    alias = {col["alias"]: col["name"] for col in colonnes.values() if "alias" in col}
    noms = [alias.get(nom, nom) for nom in entete]
    manquantes = [nom for nom in colonnes if nom not in noms]
    inconnues = set(noms) - colonnes.keys()
    doublons = len(noms) - len(set(noms))
    if inconnues or doublons or any(not colonnes[nom].get("optional") for nom in manquantes):
        raise ValueError(
            f"En-tête invalide : absentes={manquantes}, inconnues={inconnues}, doublons={doublons}"
        )

    types = {nom: colonnes[nom]["duckdb_type"] for nom in noms}
    complements = [f'NULL::{colonnes[nom]["duckdb_type"]} AS "{nom}"' for nom in manquantes]
    return types, complements


def ingerer_fichier(
    con: duckdb.DuckDBPyConnection,
    fichier: Path,
    source: str,
    config: dict,
    millesime: str | None,
    operateur: str | None,
) -> None:
    types, complements = schema_csv(fichier, config, millesime)
    options = config["csv"]
    projection = "*"
    params = []
    if millesime is not None:
        if "millesime" in types:
            projection += " EXCLUDE (millesime)"
        complements.append("? AS MILLESIME")
        params.append(millesime)
    if operateur is not None:
        complements.append("? AS OPERATEUR")
        params.append(operateur)
    complements.append("? AS FICHIER_SOURCE")
    params.extend([fichier.name, str(fichier), options["header"], options["delimiter"],
                   options["encoding"], options.get("dateformat", "%Y-%m-%d"), types])

    table = f"raw_{source}"
    existe = con.execute(
        "SELECT 1 FROM information_schema.tables WHERE table_schema='main' AND table_name=?",
        [table],
    ).fetchone()
    action = f'INSERT INTO "{table}" BY NAME' if existe else f'CREATE TABLE "{table}" AS'
    con.execute(f"""
        {action}
        SELECT {projection}, {", ".join(complements)}
        FROM read_csv(?, header = ?, delim = ?, encoding = ?, dateformat = ?, columns = ?,
                      auto_detect = false)
    """, params)
