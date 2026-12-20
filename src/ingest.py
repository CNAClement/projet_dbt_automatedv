
import json
from pathlib import Path

import duckdb

from pdc_public import lister_fichiers, traiter_fichier


def main() -> None:

    # Résolution des chemins
    project_dir = Path(__file__).resolve().parent.parent
    #__file__ = fichier Python courant , .parent remonte d'un niveau (src)





if __name__ == "__main__":
    main()
