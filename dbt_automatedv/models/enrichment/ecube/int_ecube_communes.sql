{{ config(materialized='ephemeral') }}

select * from (values
    ('75056', 'Paris', 'Paris', 'Île-de-France', 48.8566, 2.3522, 0.0380),
    ('69123', 'Lyon', 'Rhône', 'Auvergne-Rhône-Alpes', 45.7640, 4.8357, 0.0310),
    ('13055', 'Marseille', 'Bouches-du-Rhône', 'Provence-Alpes-Côte d''Azur', 43.2965, 5.3698, 0.0200),
    ('31555', 'Toulouse', 'Haute-Garonne', 'Occitanie', 43.6047, 1.4442, 0.0280),
    ('33063', 'Bordeaux', 'Gironde', 'Nouvelle-Aquitaine', 44.8378, -0.5792, 0.0300),
    ('44109', 'Nantes', 'Loire-Atlantique', 'Pays de la Loire', 47.2184, -1.5536, 0.0320),
    ('59350', 'Lille', 'Nord', 'Hauts-de-France', 50.6292, 3.0573, 0.0210),
    ('35238', 'Rennes', 'Ille-et-Vilaine', 'Bretagne', 48.1173, -1.6778, 0.0250),
    ('67482', 'Strasbourg', 'Bas-Rhin', 'Grand Est', 48.5734, 7.7521, 0.0240),
    ('21231', 'Dijon', 'Côte-d''Or', 'Bourgogne-Franche-Comté', 47.3220, 5.0415, 0.0180),
    ('76540', 'Rouen', 'Seine-Maritime', 'Normandie', 49.4432, 1.0993, 0.0170),
    ('37261', 'Tours', 'Indre-et-Loire', 'Centre-Val de Loire', 47.3941, 0.6848, 0.0190)
) as communes(code_commune, nom_commune, nom_departement, nom_region, lat, lon, part_initiale)
