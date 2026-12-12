# Data Engineer Documentation


## 1. Data Sources


External Data:
- Open-Meteo Air Quality API
- Location: Surabaya, East Java
- Latitude: -7.2575
- Longitude: 112.7521


Internal Data:
- Apache Web Server access.log
- Default path: /var/log/apache2/access.log


## 2. Network Check


The pipeline checks API connectivity
before retrieving external data.


## 3. Data Ingestion


- Retrieves air quality data using curl.
- Retrieves Apache access logs.


## 4. Data Cleaning


Tools:
- jq
- awk
- sort
- uniq
- tail


## 5. Data Transformation


- JSON to CSV
- Apache access log to CSV
- Statistical summary


## 6. Output Structure


data/YYYY-MM-DD/raw/
data/YYYY-MM-DD/processed/


## 7. Running the Pipeline


Local testing:


APACHE_LOG=samples/apache_access_sample.txt \
bash scripts/data_engineer_pipeline.sh


Server execution:


APACHE_LOG=/var/log/apache2/access.log \
bash scripts/data_engineer_pipeline.sh


## 8. Output Files


- air_quality_latest.csv
- web_access_latest.csv
- summary_latest.csv
