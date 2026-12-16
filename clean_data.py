"""Clean the raw Olist CSVs into MySQL-ready files (data/clean/). Run once before load_data.sql."""
import os
import pandas as pd

RAW, OUT = "data", "data/clean"
os.makedirs(OUT, exist_ok=True)

def save(df, name):
    df.to_csv(f"{OUT}/{name}.csv", index=False, na_rep="\\N")
    print(f"{name:32s}{len(df):>9,} rows")

# customers / sellers / payments: already clean
save(pd.read_csv(f"{RAW}/olist_customers_dataset.csv", dtype=str), "customers")
save(pd.read_csv(f"{RAW}/olist_sellers_dataset.csv", dtype=str), "sellers")
save(pd.read_csv(f"{RAW}/olist_order_payments_dataset.csv"), "order_payments")

# orders: header casing and dd-mm-yyyy timestamps -> ISO format
o = pd.read_csv(f"{RAW}/olist_orders_dataset.csv")
o.columns = o.columns.str.lower()
for c in [c for c in o.columns if c.endswith(("_at", "_date")) or c.startswith("order_purchase")]:
    o[c] = pd.to_datetime(o[c], format="%d-%m-%Y %H:%M", errors="coerce").dt.strftime("%Y-%m-%d %H:%M:%S")
save(o, "orders")

# order items
save(pd.read_csv(f"{RAW}/olist_order_items_dataset.csv"), "order_items")

# products: fix the 'lenght' typo in the source headers (category names are already in English)
p = pd.read_csv(f"{RAW}/olist_products_dataset.csv")
p = p.rename(columns={"product_name_lenght": "product_name_length", "product_description_lenght": "product_description_length"})
save(p, "products")
