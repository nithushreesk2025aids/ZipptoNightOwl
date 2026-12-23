# Zippto Night Owl 🌙

## Project Overview
An end-to-end Data Analytics project to understand whether late-night orders are making or losing money for Zippto.

## Objective
Analyze late-night orders, customer behavior, revenue, refunds, and contribution margins to evaluate the profitability of late-night operations.

## Business Questions
This project focuses on answering 12 key business questions related to:
- Delivered orders and data quality
- City-wise GMV performance
- Late-night order share
- Average order value (AOV)
- On-time delivery performance
- Contribution margin and profitability
- City-wise night losses
- Customer repeat rate
- Refund rates
- Duplicate records
- Timestamp standardization
- Free-delivery experiment performance

## Tools Used
- Python (Pandas)
- Google Colab
- Power BI
- Power Query
- SQL
- GitHub

## Project Structure
- `Raw_Data` – Original source datasets
- `Cleaned_Data` – Cleaned delivered, refund, and cancelled datasets
- `SQL_Queries` – SQL queries used for analysis
- `Analysis` – Data analysis and calculations
- `PowerBI` – Power BI dashboard file
- `Report` – Final project report
- `Screenshots` – Project evidence and outputs

## Data Cleaning Completed
The data cleaning process included:
- Duplicate order identification and removal
- Test order removal
- City name standardization
- Timestamp conversion to Indian Standard Time (IST)
- Separation of delivered, refund, and cancelled orders
- Refund records linked to their original orders
- Data quality validation

The cleaned datasets are uploaded to this repository.

**Note:** The delivered orders dataset is stored as `delivered_orders_clean.csv.gz` to reduce file size. It can be read directly using Python Pandas:

```python
import pandas as pd

df = pd.read_csv("delivered_orders_clean.csv.gz")
```

## Project Status
Day 1 – Data cleaning completed and cleaned datasets uploaded to GitHub.

## Author
Data Analytics Project
