import csv
import json
import shutil
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

import duckdb

from ingest import RACINE, charger


class TestIngestion(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.racine = Path(temp.name)
        shutil.copytree(RACINE / "parm", self.racine / "parm")
        self.ld6 = self.racine / "jeux_de_donnees/LD6"
        self.entree = self.ld6 / "input"
        self.entree.mkdir(parents=True)
        self.base = self.racine / "data/warehouse.duckdb"

    def test_millesimes_et_rejets(self):
        source = "tb_banatic_commune"
        config = json.loads((self.racine / "parm" / f"{source}.json").read_text())
        noms = [col["name"] for col in config["columns"]]
        for date in ("20240229", "20240630", "20250229"):
            with (self.entree / f"{source}_{date}.csv").open("w", newline="") as flux:
                writer = csv.DictWriter(flux, fieldnames=noms)
                writer.writeheader()
                writer.writerow({"code_insee_de_la_commune": "01053", "millesime": "erroné"})
        (self.entree / "inconnu.csv").write_text("x\n1\n")
        (self.entree / "metadonnees_region.csv").write_text("mauvaise_colonne\n1\n")
        self.assertEqual(charger("LD6", self.racine), 1)
        self.assertEqual(len(list((self.ld6 / "KO").glob("*.csv"))), 3)
        archive = self.ld6 / "traité" / f"{source}_20240229.csv"
        shutil.copy(archive, self.entree)
        self.assertEqual(charger("LD6", self.racine), 1)
        self.assertTrue(archive.exists())
        with duckdb.connect(str(self.base)) as con:
            self.assertEqual(
                con.execute("SELECT millesime, code_insee_de_la_commune "
                            "FROM raw_tb_banatic_commune ORDER BY 1").fetchall(),
                [("20240229", "01053"), ("20240630", "01053")],
            )

    def test_entete_prive_du_mapping(self):
        dossier = self.racine / "jeux_de_donnees/IRVE/input/pdc_prive"
        dossier.mkdir(parents=True)
        config = json.loads((self.racine / "parm/pdc_prive.json").read_text())
        noms = [c.get("alias", c["name"]) for c in config["columns"] if not c.get("optional")]
        with (dossier / "2026T2_Test.csv").open("w", newline="") as flux:
            writer = csv.DictWriter(flux, fieldnames=sorted(noms))
            writer.writeheader()
            writer.writerow({"CoordonneesXY": "[50,3]", "DATE_DE_MISE_EN_SERVICE": "03/04/2026"})
        self.assertEqual(charger("IRVE", self.racine), 0)
        with duckdb.connect(str(self.base)) as con:
            self.assertEqual(
                con.execute('SELECT "Latitude et Longitude", month(DATE_DE_MISE_EN_SERVICE), '
                            'MILLESIME, OPERATEUR, NOM_PLATEFORME FROM raw_pdc_prive').fetchone(),
                ([50, 3], 4, "2026T2", "Test", None),
            )
