# Cinema Analytics & Database Management System

[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-18-blue?logo=postgresql)](https://www.postgresql.org/)
[![Python](https://img.shields.io/badge/Python-3.13+-green?logo=python)](https://www.python.org/)
[![License](https://img.shields.io/badge/License-Academic-red)](LICENSE)

> A comprehensive **ETL pipeline** and **SQL analytics platform** for movie industry data, featuring advanced database design, partitioned tables, and business intelligence queries.

---

## Project Overview

This project implements a **production-grade Database Management System (DBMS)** for storing, managing, and analyzing cinematic data. Built with **PostgreSQL 18** and **Python 3.13**, the system demonstrates:

- Real-time data ingestion from OMDb API with API key rotation
- Advanced schema design with table partitioning and normalization (3NF)
- Complex SQL analytics using Window Functions, CTEs, and Views
- Data visualization with interactive insights

**Use Case:** Film production companies, streaming platforms, and market analysts can leverage this system to identify revenue trends, genre performance, and talent evaluation metrics.

---

## Key Features

### ETL Pipeline
- **Multi-source data collection** from OMDb API (2,219+ movies)
- **Intelligent API key rotation** (proactive + reactive switching)
- **Two-phase extraction:**
  1. Search phase → Collect movie IDs
  2. Detail phase → Fetch comprehensive metadata
- **Data quality assurance:**
  - NULL handling and type validation
  - Currency normalization ($100M → 100000000)
  - Duplicate detection and removal
- **Incremental loading** with checkpoint/resume capability

### Database Architecture
- **Schema Design:**
  - 11 normalized tables (3NF compliance)
  - Composite primary keys for partitioned tables
  - 4 junction tables for many-to-many relationships
- **Performance Optimization:**
  - **Horizontal partitioning** by `release_year` (4 partitions: pre-2000, 2000s, 2010s, 2020s+)
  - B-Tree indexes on high-cardinality columns (`title`, `imdb_id`)
  - Materialized views for expensive aggregations
- **Data Integrity:**
  - Foreign key constraints with `ON DELETE CASCADE`
  - CHECK constraints for data validation
  - Transaction management with atomic commits

### Analytics Capabilities
- **25 SQL queries** covering:
  - Top-3 movies per genre (Window Functions with `DENSE_RANK`)
  - Year-over-year revenue growth (LAG + Running Totals)
  - Director-Actor collaboration networks (Self-Joins)
  - Genre profitability analysis (CTEs + Aggregations)
  - Career longevity metrics (Date functions + HAVING)
- **Custom business metrics:**
  - Success Index = `(IMDb Score × 10) + (Box Office / 1M)`
  - Hit Percentage for directors (>7.0 rating threshold)
  - Revenue per runtime minute

### Visualization
- Interactive charts using **Pandas**, **Seaborn**, and **Matplotlib**
- Insights include:
  - Revenue trends across decades
  - Budget vs. Rating correlation analysis
  - Genre popularity shifts over time

---

## Tech Stack

| Component | Technology | Version |
|-----------|-----------|---------|
| **Database** | PostgreSQL | 18 |
| **Language** | Python | 3.13.5 |
| **ETL Library** | psycopg2-binary | Latest |
| **Data Processing** | Pandas | Latest |
| **Visualization** | Matplotlib, Seaborn | Latest |
| **API Client** | Requests | Latest |
| **Environment** | python-dotenv | Latest |

---

## Project Structure

```
cinema-analytics-dbms/
│
├── data/
│   ├── raw/                                    # Original JSON from API
│   │   └── movies_3000_REAL_FINAL_2219_*.json
│   └── processed/                              # Cleaned CSV for analysis
│       └── movies_processed_final.csv
│
├── DBMS_FINAL.ipynb                            # Main ETL + Visualization notebook
├── dbms.sql                                    # Complete SQL schema + 25 queries
│
├── docs/
│   ├── DBMS Report.pdf                         # Technical report (1-2 pages)
│   ├── ER_Diagram.png                          # Entity-Relationship diagram
│   └── DBMS_Final_Project_Requirements.pdf     # Original assignment
│
├── .env.example                                # Template for API keys
├── README.md                                   # This file
└── requirements.txt                            # Python dependencies
```

---

## Installation & Setup

### Prerequisites
- **PostgreSQL 18+** installed and running
- **Python 3.13+** with pip
- **OMDb API Keys** (get free keys at [omdbapi.com](http://www.omdbapi.com/apikey.aspx))

### Step 1: Clone Repository
```bash
git clone https://github.com/yourusername/cinema-analytics-dbms.git
cd cinema-analytics-dbms
```

### Step 2: Install Dependencies
```bash
pip install -r requirements.txt
```

Or manually:
```bash
pip install pandas psycopg2-binary sqlalchemy matplotlib seaborn requests python-dotenv
```

### Step 3: Configure Environment
Create a `.env` file in the project root:
```env
# Database Credentials
DB_NAME=your_database_name
DB_USER=your_username
DB_PASSWORD=your_password
DB_HOST=localhost
DB_PORT=5432

# OMDb API Keys (Get free keys at omdbapi.com)
OMDB_API_KEY_1=your_first_key
OMDB_API_KEY_2=your_second_key  # Optional: for rate limit handling
OMDB_API_KEY_3=your_third_key   # Optional: for rate limit handling
```

### Step 4: Create Database Schema
Open `dbms.sql` in **pgAdmin** or **DBeaver** and execute the script. This will:
- Create `cinema_project` schema
- Generate 11 tables with partitions
- Set up foreign keys and indexes
- Create 1 view and 1 stored function

### Step 5: Run ETL Pipeline
Open `DBMS_FINAL.ipynb` in **Jupyter Notebook**:
```bash
jupyter notebook DBMS_FINAL.ipynb
```

**Execute cells in order:**
1. **Cell 1-2:** Load API keys and verify configuration
2. **Cell 3:** Data collection (search + details fetch) → saves to `data/raw/`
3. **Cell 4:** Data cleaning and insertion → populates PostgreSQL + saves `data/processed/movies_processed_final.csv`
4. **Cell 5:** Validation checks and statistics

**Expected Runtime:** 15-20 minutes (for 2,000+ movies with API throttling)

---

## Usage Examples

### Execute SQL Queries
After running the ETL pipeline, you can analyze data using the provided SQL queries:

```sql
-- Query 1: Top 3 movies per genre (with DENSE_RANK)
-- See dbms.sql line 82
SELECT * FROM GenreStats WHERE rank_in_genre <= 3;

-- Query 15: Success Index (Custom Metric)
-- See dbms.sql line 362
SELECT title, imdb_score, revenue,
       ROUND((imdb_score * 10) + (box_office / 1000000), 2) as success_index
FROM movies m
JOIN movie_ratings r USING (movie_id, release_year)
JOIN movie_financials f USING (movie_id, release_year)
ORDER BY success_index DESC LIMIT 10;

-- Query 20: Use Stored Function
-- See dbms.sql line 425
SELECT get_director_revenue('Christopher Nolan');
```

### Python Data Analysis
```python
import pandas as pd
import psycopg2

# Connect to database
conn = psycopg2.connect(
    dbname="your_db", user="your_user", 
    password="your_pass", host="localhost"
)

# Fetch data
query = """
    SELECT g.name, COUNT(*) as movie_count, AVG(r.imdb_score) as avg_rating
    FROM genres g
    JOIN movie_genres mg USING (genre_id)
    JOIN movie_ratings r USING (movie_id, release_year)
    GROUP BY g.name
    ORDER BY avg_rating DESC;
"""
df = pd.read_sql(query, conn)

# Visualize
import matplotlib.pyplot as plt
df.plot(x='name', y='avg_rating', kind='bar', title='Genre Performance')
plt.show()
```

---

## Database Schema Highlights

### Core Tables
| Table | Purpose | Key Features |
|-------|---------|--------------|
| **movies** | Main entity (partitioned) | Composite PK: `(movie_id, release_year)` |
| **movie_ratings** | IMDb scores & votes | FK to movies, CHECK constraint (0-10) |
| **movie_financials** | Budget & box office | FK to currencies, partitioned |
| **people** | Actors/Directors | Unique full_name, created_at timestamp |
| **movie_crew** | Junction table | Composite PK: `(movie_id, person_id, role_id)` |

### Partitioning Strategy
```sql
-- Partitioned by release_year for query optimization
movies_old      → [MINVALUE, 2000)
movies_2000s    → [2000, 2010)
movies_2010s    → [2010, 2020)
movies_2020s    → [2020, MAXVALUE]
```

**Query Performance:**
- WHERE release_year = 2023 → Scans only `movies_2020s` partition
- 3-5x faster than full table scan for date-based queries

---

## Sample Queries & Insights

### Business Question 1: Which directors have the most consistent quality?
```sql
-- Query 11: Directors with Lowest Rating Standard Deviation
SELECT full_name, COUNT(*) as movies, AVG(imdb_score) as avg_rating,
       STDDEV(imdb_score) as consistency
FROM people p
JOIN movie_crew mc USING (person_id)
JOIN movie_ratings r USING (movie_id, release_year)
WHERE role_id = (SELECT role_id FROM roles WHERE name = 'Director')
GROUP BY full_name
HAVING COUNT(*) >= 4
ORDER BY consistency ASC LIMIT 10;
```

### Business Question 2: What's the ROI of "risky but profitable" films?
```sql
-- Query 24: Low-Rated High-Grossing Movies
SELECT title, imdb_score, box_office
FROM movies m
JOIN movie_ratings r USING (movie_id, release_year)
JOIN movie_financials f USING (movie_id, release_year)
WHERE imdb_score < 6.0
ORDER BY box_office DESC LIMIT 10;
```

---

## Analytics Demonstrated

### SQL Techniques Covered
- **Joins:** INNER, LEFT, RIGHT, SELF  
- **Aggregations:** GROUP BY + HAVING  
- **Window Functions:** ROW_NUMBER, RANK, DENSE_RANK, LAG, LEAD  
- **CTEs (WITH):** Multi-step logic  
- **Subqueries:** Correlated & non-correlated  
- **Date Functions:** EXTRACT, DATE_TRUNC  
- **String Functions:** ILIKE, STRING_AGG  
- **Conditional Logic:** CASE WHEN  
- **Partition Pruning:** Queries optimized for partitioned tables  

---

## Learning Outcomes

This project demonstrates mastery of:
1. **ETL Engineering:** Building resilient data pipelines with error handling
2. **Database Design:** Normalization, partitioning, and indexing strategies
3. **SQL Proficiency:** Complex queries for business intelligence
4. **Data Quality:** Validation, cleaning, and transformation techniques
5. **Performance Tuning:** Query optimization with EXPLAIN ANALYZE

---

## Documentation

- **DBMS Report.pdf:** Technical overview (1-2 pages)
- **ER Diagram:** Visual schema representation
- **SQL File:** Complete schema + 25 annotated queries
- **Jupyter Notebook:** Step-by-step ETL process

---

## Contributing

This is an academic project. However, if you'd like to extend it:
1. Fork the repository
2. Create a feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit changes (`git commit -m 'Add AmazingFeature'`)
4. Push to branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

---

## Contact

**Anush Khachatryan**  
Email: khachatryananush2303@gmail.com  
Course: Database Management Systems (DBMS)  
Institution: Yerevan State University - Master's in Data Science

---

## AI Assistance Disclosure

AI tools (Claude, Gemini) were used for:
- Code optimization and debugging
- SQL query refinement
- Documentation enhancement

**All core logic, architectural decisions, and business insights were developed and understood by the author.** The project demonstrates independent mastery of DBMS concepts.

---

## License

This project is submitted as part of academic coursework. **For educational purposes only.**

---

## Acknowledgments

- **OMDb API** for providing movie data
- **PostgreSQL Community** for excellent documentation
- **Instructors:** Alber Makaryan, Sevada Aghasyan

---

**If you found this project helpful, consider starring the repository!**