with simulation as (
    {{ profil_pdc(source('raw', 'raw_pdc_public')) }}
)
select id_pdc, succes_simule as taux_de_succes_de_charge,
       kwh_simule as kwh_distribue_par_jour, prix_simule as prix_moyen_de_vente,
       millesime, operateur, fichier_source
from simulation
