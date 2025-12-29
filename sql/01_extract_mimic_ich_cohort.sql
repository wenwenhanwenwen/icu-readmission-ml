WITH First_ICU_Admission_III AS (
    SELECT
        subject_id,
        MIN(intime) AS first_intime
    FROM
        `physionet-data.mimiciii_clinical.icustays`
    GROUP BY
        subject_id
),

Patient_Age_Calculation_III AS (
    SELECT
        pat.subject_id,
        adm.hadm_id,
        adm.admittime,
        pat.dob,
        icu.icustay_id AS stay_id,
        icu.los,
        adm.deathtime,
        icu.outtime,
        pat.gender,
        adm.ethnicity AS race,
        CASE 
            WHEN DATE_SUB(CAST(adm.admittime AS DATE), INTERVAL 300 YEAR) = CAST(pat.dob AS DATE) THEN
                89
            ELSE 
                EXTRACT(YEAR FROM adm.admittime) - EXTRACT(YEAR FROM pat.dob) -
                CASE 
                    WHEN EXTRACT(DAYOFYEAR FROM adm.admittime) < EXTRACT(DAYOFYEAR FROM pat.dob) THEN 1 
                    ELSE 0 
                END
        END AS age
    FROM
        `physionet-data.mimiciii_clinical.patients` AS pat
    INNER JOIN
        `physionet-data.mimiciii_clinical.admissions` AS adm ON pat.subject_id = adm.subject_id
    INNER JOIN
        `physionet-data.mimiciii_clinical.icustays` AS icu ON adm.hadm_id = icu.hadm_id
    INNER JOIN
        First_ICU_Admission_III AS fia ON icu.subject_id = fia.subject_id AND icu.intime = fia.first_intime
),

Patient_Age_Calculation_IV AS (
    SELECT
        pat.subject_id,
        adm.hadm_id,
        adm.admittime,
        pat.anchor_age AS age,
        pat.anchor_year,
        pat.anchor_year_group,
        icu.stay_id,
        icu.los,
        adm.deathtime,
        icu.outtime,
        pat.gender,
        adm.race AS race,
        dia.icd_code,
        dia.seq_num,
        CASE
            WHEN EXISTS (SELECT 1 FROM `physionet-data.mimiciv_icu.icustays` AS icu WHERE icu.hadm_id = adm.hadm_id AND icu.subject_id = pat.subject_id AND icu.stay_id != icu.stay_id) THEN 1
            ELSE 0
        END AS icu_readmission_status
    FROM
        `physionet-data.mimiciv_hosp.patients` AS pat
    INNER JOIN
        `physionet-data.mimiciv_hosp.admissions` AS adm ON pat.subject_id = adm.subject_id
    INNER JOIN
        `physionet-data.mimiciv_icu.icustays` AS icu ON adm.hadm_id = icu.hadm_id
    INNER JOIN
        `physionet-data.mimiciv_hosp.diagnoses_icd` AS dia ON adm.hadm_id = dia.hadm_id
    WHERE
        dia.icd_code IN ('431', 'I610', 'I611', 'I612', 'I613', 'I614', 'I615', 'I616', 'I618', 'I619')
        AND dia.seq_num <= 2
        AND pat.anchor_age >= 18
        AND icu.los >= 1.0
        AND (adm.deathtime IS NULL OR adm.deathtime > icu.outtime)
    GROUP BY
        pat.subject_id, adm.hadm_id, adm.admittime, pat.anchor_age, pat.anchor_year,
        pat.anchor_year_group, icu.stay_id, icu.los, adm.deathtime, icu.outtime,
        pat.gender, adm.race, dia.icd_code, dia.seq_num
),

Filtered_MIMIC_III AS (
    SELECT
        pac.subject_id,
        pac.hadm_id,
        pac.admittime,
        pac.dob,
        pac.stay_id,
        pac.los,
        pac.deathtime,
        pac.outtime,
        pac.age,
        pac.gender,
        pac.race,
        dia.icd9_code AS icd_code,
        dia.seq_num,
        CASE
            WHEN EXISTS (SELECT 1 FROM `physionet-data.mimiciii_clinical.icustays` AS icu WHERE icu.hadm_id = pac.hadm_id AND icu.subject_id = pac.subject_id AND icu.icustay_id != pac.stay_id) THEN 1
            ELSE 0
        END AS icu_readmission_status
    FROM
        Patient_Age_Calculation_III AS pac
    INNER JOIN
        `physionet-data.mimiciii_clinical.diagnoses_icd` AS dia ON pac.hadm_id = dia.hadm_id
    WHERE
        dia.icd9_code IN ('431', 'I610', 'I611', 'I612', 'I613', 'I614', 'I615', 'I616', 'I618', 'I619')
        AND dia.seq_num <= 2
        AND pac.age >= 18
        AND pac.los >= 1.0
        AND (pac.deathtime IS NULL OR pac.deathtime > pac.outtime)
    GROUP BY
        pac.subject_id, pac.hadm_id, pac.admittime, pac.dob, pac.stay_id, pac.los,
        pac.deathtime, pac.outtime, pac.age, pac.gender, pac.race, dia.seq_num, dia.icd9_code
),

Hypertension_III AS (
    SELECT
        hadm_id,
        MAX(CASE WHEN icd9_code IN ('4010', '4011', '4019') THEN 1 ELSE 0 END) AS hypertension
    FROM
        `physionet-data.mimiciii_clinical.diagnoses_icd`
    GROUP BY
        hadm_id
),

Diabetes_III AS (
    SELECT
        hadm_id,
        MAX(CASE WHEN icd9_code IN ('25000', '25001', '25002', '25003', '25010', '25011', '25012', '25013', '25020', '25021', '25022', '25023', '25030', '25031', '25032', '25033', '25040', '25041', '25042', '25043', '25050', '25051', '25052', '25053', '25060', '25061', '25062', '25063', '25070', '25071', '25072', '25073', '25080', '25081', '25082', '25083', '25090', '25091', '25092', '25093') THEN 1 ELSE 0 END) AS diabetes
    FROM
        `physionet-data.mimiciii_clinical.diagnoses_icd`
    GROUP BY
        hadm_id
),

Cardiovascular_III AS (
    SELECT
        hadm_id,
        MAX(
            CASE 
                WHEN icd9_code IN ('410', '411', '412', '413', '414', '430', '431', '432', '433', '434', '435', '436', '437', '438', '440', '441', '442', '443', '444', '445') 
                THEN 1 ELSE 0 
            END
        ) AS cardiovascular_disease
    FROM
        `physionet-data.mimiciii_clinical.diagnoses_icd`
    GROUP BY
        hadm_id
),

Hydrocephalus_III AS (
    SELECT
        hadm_id,
        MAX(CASE WHEN icd9_code IN ('3313', '3314') THEN 1 ELSE 0 END) AS hydrocephalus
    FROM
        `physionet-data.mimiciii_clinical.diagnoses_icd`
    GROUP BY
        hadm_id
),

Filtered_MIMIC_IV AS (
    SELECT
        pat.subject_id,
        adm.hadm_id,
        adm.admittime,
        pat.anchor_age AS age,
        pat.anchor_year,
        pat.anchor_year_group,
        icu.stay_id,
        icu.los,
        adm.deathtime,
        icu.outtime,
        pat.gender,
        adm.race AS race,
        dia.icd_code,
        dia.seq_num,
        CASE
            WHEN EXISTS (SELECT 1 FROM `physionet-data.mimiciv_icu.icustays` AS icu WHERE icu.hadm_id = adm.hadm_id AND icu.subject_id = pat.subject_id AND icu.stay_id != icu.stay_id) THEN 1
            ELSE 0
        END AS icu_readmission_status
    FROM
        `physionet-data.mimiciv_hosp.patients` AS pat
    INNER JOIN
        `physionet-data.mimiciv_hosp.admissions` AS adm ON pat.subject_id = adm.subject_id
    INNER JOIN
        `physionet-data.mimiciv_icu.icustays` AS icu ON adm.hadm_id = icu.hadm_id
    INNER JOIN
        `physionet-data.mimiciv_hosp.diagnoses_icd` AS dia ON adm.hadm_id = dia.hadm_id
    WHERE
        dia.icd_code IN ('431', 'I610', 'I611', 'I612', 'I613', 'I614', 'I615', 'I616', 'I618', 'I619')
        AND dia.seq_num <= 2
        AND pat.anchor_age >= 18
        AND icu.los >= 1.0
        AND (adm.deathtime IS NULL OR adm.deathtime > icu.outtime)
    GROUP BY
        pat.subject_id, adm.hadm_id, adm.admittime, pat.anchor_age, pat.anchor_year,
        pat.anchor_year_group, icu.stay_id, icu.los, adm.deathtime, icu.outtime,
        pat.gender, adm.race, dia.icd_code, dia.seq_num
),

Hypertension_IV AS (
    SELECT
        hadm_id,
        MAX(CASE WHEN icd_code IN ('I10') THEN 1 ELSE 0 END) AS hypertension
    FROM
        `physionet-data.mimiciv_hosp.diagnoses_icd`
    GROUP BY
        hadm_id
),

Diabetes_IV AS (
    SELECT
        hadm_id,
        MAX(CASE WHEN icd_code IN ('E10', 'E11', 'E13', '25000', '25001', '25002', '25003', '25010', '25011', '25012', '25013', '25020', '25021', '25022', '25023', '25030', '25031', '25032', '25033', '25040', '25041', '25042', '25043', '25050', '25051', '25052', '25053', '25060', '25061', '25062', '25063', '25070', '25071', '25072', '25073', '25080', '25081', '25082', '25083', '25090', '25091', '25092', '25093') THEN 1 ELSE 0 END) AS diabetes
    FROM
        `physionet-data.mimiciv_hosp.diagnoses_icd`
    GROUP BY
        hadm_id
),

Cardiovascular_IV AS (
    SELECT
        hadm_id,
        MAX(
            CASE 
               WHEN icd_code IN ('I20', 'I21', 'I22', 'I23', 'I24', 'I25', 'I60', 'I61', 'I62', 'I63', 'I64', 'I65', 'I66', 'I67', 'I68', 'I69', 'I70', 'I71', 'I72', 'I73', 'I74', 'I77', 'I50', 'I501', 'I502', 'I5020', 'I5021', 'I5022', 'I5023', 'I503', 'I5030', 'I5031', 'I5032', 'I5033', 'I504', 'I5040', 'I5041', 'I5042', 'I5043', 'I508', 'I5081', 'I50810', 'I50811', 'I50812', 'I50813', 'I50814', 'I5082', 'I5083', 'I5084', 'I5089', 'I509') 
                THEN 1 ELSE 0 
            END
        ) AS cardiovascular_disease
    FROM
        `physionet-data.mimiciv_hosp.diagnoses_icd`
    GROUP BY
        hadm_id
),

Hydrocephalus_IV AS (
    SELECT
        hadm_id,
        MAX(CASE WHEN icd_code IN ('G91','G910','G911') THEN 1 ELSE 0 END) AS hydrocephalus
    FROM
        `physionet-data.mimiciv_hosp.diagnoses_icd`
    GROUP BY
        hadm_id
),

Vital_Signs_Labs_III AS (
    SELECT
        ce.subject_id,
        ce.hadm_id,
        ce.icustay_id AS stay_id,
        MAX(CASE WHEN itemid IN (220045, 618) THEN valuenum ELSE NULL END) AS heart_rate,
        MAX(CASE WHEN itemid IN (220179, 455) THEN valuenum ELSE NULL END) AS systolic_bp,
        MAX(CASE WHEN itemid IN (220180, 8440) THEN valuenum ELSE NULL END) AS diastolic_bp,
        MAX(CASE WHEN itemid IN (220210, 619) THEN valuenum ELSE NULL END) AS respiratory_rate,
        MAX(CASE WHEN itemid IN (676, 223762, 677,3655) THEN valuenum ELSE NULL END) AS temperature,
        MAX(CASE WHEN itemid IN (220277) THEN valuenum ELSE NULL END) AS oxygen_saturation_chart,
        MAX(CASE WHEN itemid IN (220621, 807) THEN valuenum ELSE NULL END) AS glucose,
        MAX(CASE WHEN itemid IN (198, 226755) THEN valuenum ELSE NULL END) AS gcs
    FROM
        `physionet-data.mimiciii_clinical.chartevents` AS ce
    WHERE
        ce.subject_id IN (SELECT subject_id FROM Filtered_MIMIC_III)
    GROUP BY
        ce.subject_id, ce.hadm_id, ce.icustay_id
),

Oxygen_Saturation_Lab_III AS (
    SELECT
        le.subject_id,
        le.hadm_id,
        MAX(CASE WHEN itemid IN (50817) THEN valuenum ELSE NULL END) AS oxygen_saturation_lab
    FROM
        `physionet-data.mimiciii_clinical.labevents` AS le
    WHERE
        le.subject_id IN (SELECT subject_id FROM Filtered_MIMIC_III)
    GROUP BY
        le.subject_id, le.hadm_id
),

WBC_Count_III AS (
    SELECT
        le.subject_id,
        le.hadm_id,
        MAX(CASE WHEN itemid = 51301 THEN valuenum ELSE NULL END) AS white_blood_cell_count
    FROM
        `physionet-data.mimiciii_clinical.labevents` AS le
    WHERE
        le.subject_id IN (SELECT subject_id FROM Filtered_MIMIC_III)
    GROUP BY
        le.subject_id, le.hadm_id
),

Hemoglobin_III AS (
    SELECT
        subject_id,
        hadm_id,
        MAX(valuenum) AS hemoglobin
    FROM (
        SELECT
            subject_id,
            hadm_id,
            valuenum
        FROM
            `physionet-data.mimiciii_clinical.chartevents`
        WHERE
            itemid IN (814, 220228)
        UNION ALL
        SELECT
            subject_id,
            hadm_id,
            valuenum
        FROM
            `physionet-data.mimiciii_clinical.labevents`
        WHERE
            itemid IN (50811, 51222, 50811)
    ) AS combined
    GROUP BY
        subject_id, hadm_id
),

Vital_Signs_Labs_IV AS (
    SELECT
        le.subject_id,
        le.hadm_id,
        le.stay_id,
        MAX(CASE WHEN itemid IN (220045, 618) THEN value ELSE NULL END) AS heart_rate,
        MAX(CASE WHEN itemid IN (220179, 615) THEN value ELSE NULL END) AS systolic_bp,
        MAX(CASE WHEN itemid IN (220181, 8440) THEN value ELSE NULL END) AS diastolic_bp,
        MAX(CASE WHEN itemid IN (220210, 619) THEN value ELSE NULL END) AS respiratory_rate,
        MAX(CASE WHEN itemid IN (223762,224027) THEN value ELSE NULL END) AS temperature,
        MAX(CASE WHEN itemid IN (220277, 646) THEN value ELSE NULL END) AS oxygen_saturation_chart,
        MAX(CASE WHEN itemid IN (220621, 807) THEN value ELSE NULL END) AS glucose,
        MAX(CASE WHEN itemid IN (220739) AND SAFE_CAST(valuenum AS FLOAT64) IS NOT NULL THEN SAFE_CAST(valuenum AS FLOAT64) ELSE NULL END) AS gcs_eye_opening,
        MAX(CASE WHEN itemid IN (223900) AND SAFE_CAST(valuenum AS FLOAT64) IS NOT NULL THEN SAFE_CAST(valuenum AS FLOAT64) ELSE NULL END) AS gcs_motor_response,
        MAX(CASE WHEN itemid IN (223901) AND SAFE_CAST(valuenum AS FLOAT64) IS NOT NULL THEN SAFE_CAST(valuenum AS FLOAT64) ELSE NULL END) AS gcs_verbal_response,
        (COALESCE(MAX(CASE WHEN itemid IN (220739) AND SAFE_CAST(valuenum AS FLOAT64) IS NOT NULL THEN SAFE_CAST(valuenum AS FLOAT64) ELSE NULL END), 0) +
         COALESCE(MAX(CASE WHEN itemid IN (223900) AND SAFE_CAST(valuenum AS FLOAT64) IS NOT NULL THEN SAFE_CAST(valuenum AS FLOAT64) ELSE NULL END), 0) +
         COALESCE(MAX(CASE WHEN itemid IN (223901) AND SAFE_CAST(valuenum AS FLOAT64) IS NOT NULL THEN SAFE_CAST(valuenum AS FLOAT64) ELSE NULL END), 0)) AS gcs
    FROM
        `physionet-data.mimiciv_icu.chartevents` AS le
    WHERE
        le.subject_id IN (SELECT subject_id FROM Filtered_MIMIC_IV)
    GROUP BY
        le.subject_id, le.hadm_id, le.stay_id
),

Oxygen_Saturation_Lab_IV AS (
    SELECT
        le.subject_id,
        le.hadm_id,
        MAX(CASE WHEN itemid IN (50817) THEN value ELSE NULL END) AS oxygen_saturation_lab
    FROM
        `physionet-data.mimiciv_hosp.labevents` AS le
    WHERE
        le.subject_id IN (SELECT subject_id FROM Filtered_MIMIC_IV)
    GROUP BY
        le.subject_id, le.hadm_id
),

WBC_Count_IV AS (
    SELECT
        le.subject_id,
        le.hadm_id,
        MAX(CASE WHEN itemid IN (51755, 51756, 51301) THEN value ELSE NULL END) AS white_blood_cell_count
    FROM
        `physionet-data.mimiciv_hosp.labevents` AS le
    WHERE
        le.subject_id IN (SELECT subject_id FROM Filtered_MIMIC_IV)
    GROUP BY
        le.subject_id, le.hadm_id
),

Hemoglobin_IV AS (
    SELECT
        le.subject_id,
        le.hadm_id,
        MAX(CASE WHEN itemid IN (50811, 51222) THEN value ELSE NULL END) AS hemoglobin
    FROM
        `physionet-data.mimiciv_hosp.labevents` AS le
    WHERE
        le.subject_id IN (SELECT subject_id FROM Filtered_MIMIC_IV)
    GROUP BY
        le.subject_id, le.hadm_id
),

Mechanical_Ventilation_III AS (
    SELECT
        subject_id,
        hadm_id,
        icustay_id AS stay_id,
        1 AS ventilation_usage  -- Assuming presence of procedure indicates usage
    FROM
        `physionet-data.mimiciii_clinical.procedureevents_mv`
    WHERE
        itemid IN (225792, 226730) -- Example item IDs for ventilation
    GROUP BY
        subject_id, hadm_id, icustay_id
),

Mechanical_Ventilation_IV AS (
    SELECT
        subject_id,
        hadm_id,
        stay_id,
        1 AS ventilation_usage
    FROM
        `physionet-data.mimiciv_icu.procedureevents`
    WHERE
        itemid IN (225792, 226730)
    GROUP BY
        subject_id, hadm_id, stay_id
)

SELECT 
    'MIMIC-III' AS dataset,
    base.subject_id,
    base.hadm_id,
    base.admittime,
    base.stay_id,
    base.los,
    base.deathtime,
    base.outtime,
    base.age,
    base.gender,
    CASE WHEN base.race = 'WHITE' THEN 'White'
         WHEN base.race = 'BLACK' THEN 'Black'
         WHEN base.race = 'ASIAN' THEN 'Asian'
         ELSE 'Other' END AS race,
    base.icd_code,
    base.seq_num,
    base.icu_readmission_status,
    ht.hypertension,
    db.diabetes,
    cv.cardiovascular_disease,
    hc.hydrocephalus,
    SAFE_CAST(vs.heart_rate AS FLOAT64) AS heart_rate,
    SAFE_CAST(vs.systolic_bp AS FLOAT64) AS systolic_bp,
    SAFE_CAST(vs.diastolic_bp AS FLOAT64) AS diastolic_bp,
    SAFE_CAST(vs.respiratory_rate AS FLOAT64) AS respiratory_rate,
    SAFE_CAST(vs.temperature AS FLOAT64) AS temperature,
    COALESCE(SAFE_CAST(vs.oxygen_saturation_chart AS FLOAT64), SAFE_CAST(os.oxygen_saturation_lab AS FLOAT64)) AS oxygen_saturation,
    SAFE_CAST(vs.glucose AS FLOAT64) AS glucose,
    SAFE_CAST(vs.gcs AS FLOAT64) AS gcs,
    SAFE_CAST(wbc.white_blood_cell_count AS FLOAT64) AS white_blood_cell_count,
    SAFE_CAST(hgb.hemoglobin AS FLOAT64) AS hemoglobin,
    COALESCE(CAST(mv.ventilation_usage AS INT64), 0) AS ventilation_usage
FROM Filtered_MIMIC_III AS base
LEFT JOIN Vital_Signs_Labs_III AS vs ON base.subject_id = vs.subject_id AND base.hadm_id = vs.hadm_id AND base.stay_id = vs.stay_id
LEFT JOIN Oxygen_Saturation_Lab_III AS os ON base.subject_id = os.subject_id AND base.hadm_id = os.hadm_id
LEFT JOIN WBC_Count_III AS wbc ON base.subject_id = wbc.subject_id AND base.hadm_id = wbc.hadm_id
LEFT JOIN Hemoglobin_III AS hgb ON base.subject_id = hgb.subject_id AND base.hadm_id = hgb.hadm_id
LEFT JOIN Mechanical_Ventilation_III AS mv ON base.subject_id = mv.subject_id AND base.hadm_id = mv.hadm_id AND base.stay_id = mv.stay_id
LEFT JOIN Hypertension_III AS ht ON base.hadm_id = ht.hadm_id
LEFT JOIN Diabetes_III AS db ON base.hadm_id = db.hadm_id
LEFT JOIN Cardiovascular_III AS cv ON base.hadm_id = cv.hadm_id
LEFT JOIN Hydrocephalus_III AS hc ON base.hadm_id = hc.hadm_id

UNION ALL

SELECT 
    'MIMIC-IV' AS dataset,
    base.subject_id,
    base.hadm_id,
    base.admittime,
    base.stay_id,
    base.los,
    base.deathtime,
    base.outtime,
    base.age,
    base.gender,
    CASE WHEN base.race = 'WHITE' THEN 'White'
         WHEN base.race = 'BLACK' THEN 'Black'
         WHEN base.race = 'ASIAN' THEN 'Asian'
         ELSE 'Other' END AS race,
    base.icd_code,
    base.seq_num,
    base.icu_readmission_status,
    ht.hypertension,
    db.diabetes,
    cv.cardiovascular_disease,
    hc.hydrocephalus,
    SAFE_CAST(vs.heart_rate AS FLOAT64) AS heart_rate,
    SAFE_CAST(vs.systolic_bp AS FLOAT64) AS systolic_bp,
    SAFE_CAST(vs.diastolic_bp AS FLOAT64) AS diastolic_bp,
    SAFE_CAST(vs.respiratory_rate AS FLOAT64) AS respiratory_rate,
    SAFE_CAST(vs.temperature AS FLOAT64) AS temperature,
    COALESCE(SAFE_CAST(vs.oxygen_saturation_chart AS FLOAT64), SAFE_CAST(os.oxygen_saturation_lab AS FLOAT64)) AS oxygen_saturation,
    SAFE_CAST(vs.glucose AS FLOAT64) AS glucose,
    SAFE_CAST(vs.gcs AS FLOAT64) AS gcs,
    SAFE_CAST(wbc.white_blood_cell_count AS FLOAT64) AS white_blood_cell_count,
    SAFE_CAST(hgb.hemoglobin AS FLOAT64) AS hemoglobin,
    COALESCE(CAST(mv.ventilation_usage AS INT64), 0) AS ventilation_usage
FROM Filtered_MIMIC_IV AS base
LEFT JOIN Vital_Signs_Labs_IV AS vs ON base.subject_id = vs.subject_id AND base.hadm_id = vs.hadm_id AND base.stay_id = vs.stay_id
LEFT JOIN Oxygen_Saturation_Lab_IV AS os ON base.subject_id = os.subject_id AND base.hadm_id = os.hadm_id
LEFT JOIN WBC_Count_IV AS wbc ON base.subject_id = wbc.subject_id AND base.hadm_id = wbc.hadm_id
LEFT JOIN Hemoglobin_IV AS hgb ON base.subject_id = hgb.subject_id AND base.hadm_id = hgb.hadm_id
LEFT JOIN Mechanical_Ventilation_IV AS mv ON base.subject_id = mv.subject_id AND base.hadm_id = mv.hadm_id AND base.stay_id = mv.stay_id
LEFT JOIN Hypertension_IV AS ht ON base.hadm_id = ht.hadm_id
LEFT JOIN Diabetes_IV AS db ON base.hadm_id = db.hadm_id
LEFT JOIN Cardiovascular_IV AS cv ON base.hadm_id = cv.hadm_id
LEFT JOIN Hydrocephalus_IV AS hc ON base.hadm_id = hc.hadm_id;

