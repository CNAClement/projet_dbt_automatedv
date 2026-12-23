{% macro controle_ecarts_ecube(entree, sortie, cle, succes) %}
with comparaison as (
    select coalesce(r.millesime, e.millesime) as millesime,
        r.{{ cle }} as brut, e.{{ cle }} as retour,
        r.prix_moyen_de_vente <> e.prix_moyen_de_vente as prix,
        r.kwh_distribue_par_jour <> e.kwh_distribue_par_jour as energie,
        r.{{ succes }} <> e.{{ succes }} as succes
    from {{ entree }} r
    full join {{ sortie }} e using (millesime, {{ cle }})
)
select millesime
from comparaison
group by millesime
having count(retour) <> count(*)
    or count(distinct retour) <> count(*)
    or count(brut) = 0
    or count(*) - count(brut) not between 0.05 * count(brut) and 0.10 * count(brut)
    or count(*) filter (where prix or energie or succes) not between 0.15 * count(brut) and 0.20 * count(brut)
    or count(*) filter (where prix) = 0
    or count(*) filter (where energie) = 0
    or count(*) filter (where succes) = 0
{% endmacro %}
