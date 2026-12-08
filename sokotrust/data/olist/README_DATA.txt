Olist Brazilian E-Commerce dataset - 8 CSV files used by SokoTrust.
Source: Kaggle "olistbr/brazilian-ecommerce", obtained via the public GitHub mirror
spdrio/Brazilian-E-Commerce-Public-Dataset-by-Olist (customers file byte-identical to the Kaggle download).
Preparation done before loading (content unchanged):
 - removed the UTF-8 BOM from product_category_name_translation.csv
 - 4,003 review comments/titles that contained line breaks were joined onto one line (breaks -> spaces)
Row counts: customers 99,441 | sellers 3,095 | products 32,951 | orders 99,441 | order_items 112,650
            payments 103,886 | reviews 100,000 (incl. 827 duplicate review_ids) | category translation 71
