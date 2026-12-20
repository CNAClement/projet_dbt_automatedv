
SELECT
    *,
    'TEST_1' AS test_1,
    123 AS test_2
FROM {{ source('raw', 'raw_pdc_public') }}
