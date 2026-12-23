import argparse
import csv
import json
import re
from datetime import datetime
from pathlib import Path

import duckdb

from common import ingerer_fichier

RACINE = Path(__file__).resolve().parents[1]
IRVE = ("pdc_public", "pdc_prive")


def identifier(fichier: Path, configs: dict) -> tuple[str, str | None, str | None]:
    if fichier.parent.name in IRVE:
        match = re.fullmatch(r"(\d{4}T[1-4])_(.+)\.csv", fichier.name)
        if match:
            return fichier.parent.name, match[1], match[2]
    else:
        for source, config in configs.items():
            for modele in config["file_patterns"]:
                motif = re.escape(modele).replace("AAAAMMJJ", r"(\d{8})").replace("AAAA", r"(\d{4})")
                match = re.fullmatch(motif, fichier.name)
                if match:
                    if not match.groups():
                        return source, None, None
                    date = match[1]
                    datetime.strptime(date, "%Y%m%d" if len(date) == 8 else "%Y")
                    return source, date, None
    raise ValueError("Nom de fichier non reconnu")


def deplacer_fichier(fichier: Path, destination: Path) -> None:
    if destination.exists():
        raise FileExistsError(f"Destination déjà occupée : {destination}")
    fichier.rename(destination)


def traiter_dossier(con: duckdb.DuckDBPyConnection, dossier: Path, configs: dict) -> int:
    entree = dossier if dossier.name == "input" else dossier.parent
    suffixe = dossier.relative_to(entree)
    traite = entree.parent / "traité" / suffixe
    ko = entree.parent / "KO" / suffixe
    for chemin in (dossier, traite, ko):
        chemin.mkdir(parents=True, exist_ok=True)

    erreurs = 0
    for fichier in sorted(dossier.glob("*.csv")):
        archive = traite / fichier.name
        try:
            source, millesime, operateur = identifier(fichier, configs)
            if archive.exists():
                raise FileExistsError(f"Fichier déjà traité : {archive}")
            ingerer_fichier(con, fichier, source, configs[source], millesime, operateur)
        except (ValueError, OSError, csv.Error, duckdb.Error) as erreur:
            print(f"[KO] {fichier.name} : {erreur}")
            deplacer_fichier(fichier, ko / fichier.name)
            erreurs += 1
        else:
            deplacer_fichier(fichier, archive)
            print(f"[OK] {fichier.name} -> raw_{source}")
    return erreurs


def charger(flux: str = "tout", racine: Path = RACINE) -> int:
    dossiers = {}
    for chemin in sorted((racine / "parm").glob("*.json")):
        source = chemin.stem
        domaine = "IRVE" if source in IRVE else "LD6"
        if flux not in ("tout", domaine, source):
            continue
        config = json.loads(chemin.read_text(encoding="utf-8"))
        dossier = racine / config["source_directory"]
        dossiers.setdefault(dossier, {})[source] = config
    if not dossiers:
        raise ValueError(f"Aucune configuration pour {flux}")
    base = racine / "data" / "warehouse.duckdb"
    base.parent.mkdir(exist_ok=True)
    with duckdb.connect(str(base)) as con:
        erreurs = sum(traiter_dossier(con, dossier, configs) for dossier, configs in dossiers.items())
    return int(erreurs > 0)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Chargement des CSV dans les tables RAW DuckDB")
    parser.add_argument("flux", nargs="?", default="tout", choices=["tout", "IRVE", "LD6", *IRVE])
    raise SystemExit(charger(parser.parse_args().flux))
