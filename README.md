# Uncertainty-Aware Type 2 Diabetes Screening in Bangladesh Using Class-Conditional Conformal Prediction

Code for the paper *"Uncertainty-Aware Type 2 Diabetes Screening in Bangladesh Using Class-Conditional Conformal Prediction"* (IEEE QPAIN 2027).

This repository contains a leakage-free evaluation of machine learning models on the public **DiaHealth** dataset, and a screener that uses **Mondrian (class-conditional) conformal prediction**. Instead of a hard yes/no answer, the screener gives one of three outputs:

| Output | Prediction set | Action |
|---|---|---|
| **Rule out** | {0} | Routine re-screening |
| **Refer** | {0, 1} or ∅ | Confirmatory HbA1c or fasting plasma glucose test |
| **Flag** | {1} | See a doctor and confirm |

> **Not a diagnostic tool.** This is research code for screening studies. It must not be used to diagnose diabetes or make clinical decisions.

---

## Key results

All results are means over **20 repeated stratified splits** (60% train / 20% calibration / 20% test).

**Leakage inflates published results (Random Forest):**

| Protocol | Accuracy | Sensitivity | F1 |
|---|---|---|---|
| Random oversampling *before* split (leaky) | 0.991 | 1.000 | 0.991 |
| Random oversampling on *training data only* (correct) | 0.940 | 0.264 | 0.359 |

**Leakage-free discrimination:** the best model reaches an AUROC of about 0.88, and all seven models (LR, RF, XGBoost, LightGBM, CatBoost, soft voting, stacking) are within 0.03 AUROC of each other. Without glucose, the AUROC is 0.81–0.82.

**Conformal referral at a 90% target coverage:**
- Standard (marginal) conformal prediction covers only **24%** of diabetics with the Random Forest.
- Mondrian conformal prediction covers **91–94%** of diabetics for every model.
- With the Random Forest, the screener rules out **55%** of patients (NPV **99.2%**), refers **31%**, and is correct on **85%** of the cases it decides.

---

## Repository contents

```
.
├── DiaHealth_paper_notebook.ipynb   # all experiments, tables, figures and model export
├── requirements.txt
└── README.md
```

---

## Dataset

This project uses the public **DiaHealth** dataset: 5,437 Bangladeshi patients, 14 attributes, and 344 diabetic patients (6.33%).

- Mendeley Data: https://doi.org/10.17632/7m7555vgrn.1

The dataset is **not included** in this repository. Download it from the link above and either:
- attach it as a Kaggle dataset, or
- place the CSV in the same folder as the notebook (or in `data/`).

The notebook searches for a CSV file with a `diabetic` column automatically. You can also set `DATA_PATH` in the setup cell.

Please cite the dataset's authors if you use it.

---

## Requirements

- Python 3.9 or newer
- About 35–40 minutes on a standard CPU for the full run of 20 splits (tested on Kaggle)

Install the packages with:

```bash
pip install -r requirements.txt
```

`requirements.txt`:

```
numpy
pandas
scipy
scikit-learn
xgboost
lightgbm
catboost
imbalanced-learn
matplotlib
joblib
```

The first cell of the notebook also installs `xgboost`, `lightgbm`, `catboost` and `imbalanced-learn` if they are missing.

---

## How to run

### Option 1: Kaggle (recommended)
1. Create a new notebook and upload `DiaHealth_paper_notebook.ipynb`.
2. Add the DiaHealth dataset as an input.
3. Click **Run All**.

### Option 2: Local or Google Colab
1. Install the requirements.
2. Put the DiaHealth CSV next to the notebook.
3. Open the notebook in Jupyter or Colab and run all cells.

For a quick test, set `N_REPEATS = 5` in the setup cell. The paper uses `N_REPEATS = 20`.

---

## What the notebook does

1. **Cleaning:** sets implausible values to missing (age > 100, pulse < 40 bpm, glucose < 2 mmol/L, height < 1.20 m, weight < 25 kg; 51 rows), and recomputes BMI from height and weight.
2. **Leakage experiment:** compares random oversampling and SMOTE applied before the split (leaky) against training data only (correct).
3. **Model comparison:** five classifiers with class weights plus two ensembles, on four feature sets (with and without glucose, each with or without engineered features). Median imputation is fitted on training data only.
4. **Statistics:** paired Wilcoxon tests against the Random Forest over the 20 splits.
5. **Conformal prediction:** marginal and Mondrian split conformal prediction at 90% and 95% target coverage, a confidence-band baseline with a matched referral rate, and asymmetric per-class targets.
6. **Calibration:** reliability diagrams and expected calibration error.
7. **Glucose-only baseline:** glucose alone and the 7.0 mmol/L cut-off (last cell).
8. **Deployment:** trains the final Random Forest models (with and without glucose) on 75% of the data, computes the Mondrian thresholds on the other 25%, and saves them for the API.

---

## Outputs

Running the notebook creates an `outputs/` folder:

| Folder | Contents |
|---|---|
| `outputs/tables/` | CSV files for every table in the paper (discrimination, leakage, conformal results, asymmetric targets, decision matrix, calibration, glucose-only baseline) |
| `outputs/figures/` | All figures as PDF and PNG |
| `outputs/deploy/` | Trained models (`rf_*.joblib`) and `model_meta.json` with the Mondrian thresholds, used by the web API |

---

## Citation

If you use this code, please cite the paper (details will be added after publication):

```bibtex
@inproceedings{diahealth_conformal_2027,
  title     = {Uncertainty-Aware Type 2 Diabetes Screening in Bangladesh Using Class-Conditional Conformal Prediction},
  author    = {TODO},
  booktitle = {Proceedings of the IEEE International Conference on Quantum Photonics, Artificial Intelligence, and Networking (QPAIN)},
  year      = {2027}
}
```

---

## License

Add a license before publishing, for example the MIT License. The DiaHealth dataset is covered by its own licence on Mendeley Data.
