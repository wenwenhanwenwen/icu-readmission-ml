## ICU Readmission Prediction (MIMIC-III & IV)

## Overview
End-to-end machine learning pipeline to predict ICU readmission risk using real-world clinical data, with a focus on class imbalance, model interpretability, and robust evaluation.

## Dataset
- MIMIC-III and MIMIC-IV (2,144 ICU patients)
- Raw data not included due to data use agreements. To reproduce, run sql/01_extract_mimic_ich_cohort.sql and save output as data/processed_data.csv.

## Methods
- Feature selection: RFECV
- Class imbalance handling: RandomUnderSampler
- Models: Random Forest, XGBoost, LightGBM, AdaBoost
- Hyperparameter tuning: Optuna
- Interpretability: SHAP and ablation studies

## Results
- AUC: 0.87
- Minority-class recall: 84%
- Features reduced: 50 → 21

## Repository Structure
- `sql/`: cohort extraction queries
- `notebooks/`: preprocessing, modeling, evaluation, interpretability
