from pathlib import Path
import json
import duckdb
import re
import shutil

# Résolution des chemins
project_dir = Path(__file__).resolve().parent.parent
#__file__ = fichier Python courant , .parent remonte d'un niveau (src)


parm_dir = project_dir / "parm" 

def lecture_fichier_config(fichier_config):
    with fichier_config.open("r", encoding="utf-8") as f:
        config = json.load(f)
    return config

def recuperer_parametres(config, nom_dir_traite, nom_dir_ko):
    dossier_input = project_dir / config["source_directory"]

    dossier_traite = dossier_input.parent / nom_dir_traite
    dossier_ko = dossier_input.parent / nom_dir_ko
    return dossier_input, dossier_traite, dossier_ko

dossier_db = project_dir / "data"
dossier_db.mkdir(parents=True, exist_ok=True)
fichier_db = dossier_db / "warehouse.duckdb"


def lister_fichiers(dossier_input: Path) -> list[Path]:
    """Retourne la liste triée des fichiers CSV à traiter."""
    return sorted(dossier_input.glob("*.csv"))


def extraire_metadonnees(fichier: Path) -> tuple[str, str] | None:
    """Extrait le millésime et l'opérateur depuis le nom du fichier."""

    pattern = r"(?P<millesime>\d{4}T[1-4])_(?P<operateur>.+)\.csv"

    match = re.fullmatch(pattern, fichier.name)

    if match is None:
        return None

    return match.group("millesime"), match.group("operateur")


def table_existe(con: duckdb.DuckDBPyConnection , table_name: str) -> bool:
    """Vérifie si la table RAW existe dans le schéma main."""

    resultat = con.execute(
        """
        SELECT EXISTS (
            SELECT 1
            FROM information_schema.tables
            WHERE table_schema = 'main'
              AND table_name = ?
        )
        """,
        [table_name]
    ).fetchone()

    return resultat[0]


def ingerer_fichier(
    con: duckdb.DuckDBPyConnection,
    fichier: Path,
    millesime: str,
    operateur: str,
    config: dict,
    table_name: str,
    requete_ctas: str,
    requete_insert: str
) -> None:
    """Ingère un fichier CSV dans la table RAW, dans une transaction individuelle."""

    colonnes = {
        col["name"]: col["duckdb_type"]
        for col in config["columns"]
    }

    parametres = [
        millesime,
        operateur,
        fichier.name,
        str(fichier),
        config["csv"]["header"],
        config["csv"]["delimiter"],
        config["csv"]["encoding"],
        colonnes
    ]

    con.execute("BEGIN TRANSACTION")

    try:
        if table_existe(con, table_name):
            con.execute(requete_insert, parametres)
        else:
            con.execute(requete_ctas, parametres)

        con.execute("COMMIT")

    except Exception:
        con.execute("ROLLBACK")
        raise


def deplacer_fichier(fichier: Path, dossier_destination: Path) -> None:
    """Déplace un fichier vers son répertoire de destination."""

    dossier_destination.mkdir(parents=True, exist_ok=True)

    destination = dossier_destination / fichier.name

    if destination.exists():
        raise FileExistsError(
            f"Le fichier existe déjà dans le répertoire de destination : {destination}"
        )

    shutil.move(str(fichier), str(destination))


def traiter_fichier(
    con: duckdb.DuckDBPyConnection,
    fichier: Path,
    config: dict,
    dossier_traite: Path,
    dossier_ko: Path,
    table_name: str,
    requete_ctas: str,
    requete_insert: str
) -> None:
    """Traite un fichier et le déplace selon le résultat de l'ingestion."""

    metadonnees = extraire_metadonnees(fichier)

    if metadonnees is None:
        print(f"[KO] Nom de fichier invalide : {fichier.name}")
        deplacer_fichier(fichier, dossier_ko)
        return

    millesime, operateur = metadonnees

    try:
        ingerer_fichier(
            con,
            fichier,
            millesime,
            operateur,
            config,
            table_name,
            requete_ctas,
            requete_insert
        )

    except Exception as erreur:
        print(f"[KO] Erreur d'ingestion : {fichier.name} - {erreur}")
        deplacer_fichier(fichier, dossier_ko)
        return

    try:
        deplacer_fichier(fichier, dossier_traite)
        print(f"[OK] {fichier.name}")

    except Exception as erreur:
        print(
            f"[ATTENTION] {fichier.name} a été ingéré, "
            f"mais son déplacement a échoué : {erreur}"
        )




# Connexion DuckDB
con = duckdb.connect(str(fichier_db)
#,config={"storage_compatibility_version": "v1.5.0"} #forçage de version obligatoire car le format plus récent 2.0 est incompatible avec le moteur inclu nativement dans DBT 2.0
)
