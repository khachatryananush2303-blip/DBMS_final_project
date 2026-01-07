--  Schema-ի ստեղծում
CREATE SCHEMA IF NOT EXISTS cinema_project;
SET search_path TO cinema_project;

-- Մաքրում ենք հին աղյուսակները 
DROP TABLE IF EXISTS movie_crew CASCADE;
DROP TABLE IF EXISTS movie_genres CASCADE;
DROP TABLE IF EXISTS movie_languages CASCADE;
DROP TABLE IF EXISTS movie_countries CASCADE;
DROP TABLE IF EXISTS movie_financials CASCADE;
DROP TABLE IF EXISTS movie_ratings CASCADE;
DROP TABLE IF EXISTS movies CASCADE;
DROP TABLE IF EXISTS people CASCADE;
DROP TABLE IF EXISTS roles CASCADE;
DROP TABLE IF EXISTS genres CASCADE;
DROP TABLE IF EXISTS languages CASCADE;
DROP TABLE IF EXISTS countries CASCADE;
DROP TABLE IF EXISTS content_ratings CASCADE;
DROP TABLE IF EXISTS currencies CASCADE;


-- 1. LOOKUP TABLES (ԲԱՌԱՐԱՆՆԵՐ)

CREATE TABLE content_ratings (
    rating_id SERIAL PRIMARY KEY,
    code VARCHAR(10) UNIQUE NOT NULL,
    description TEXT
);

CREATE TABLE genres (
    genre_id SERIAL PRIMARY KEY,
    name VARCHAR(50) UNIQUE NOT NULL
);

CREATE TABLE people (
    person_id SERIAL PRIMARY KEY,
    full_name VARCHAR(255) UNIQUE NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE roles (
    role_id SERIAL PRIMARY KEY,
    name VARCHAR(50) UNIQUE NOT NULL
);

CREATE TABLE languages (
    language_id SERIAL PRIMARY KEY,
    name VARCHAR(50) UNIQUE NOT NULL
);

CREATE TABLE countries (
    country_id SERIAL PRIMARY KEY,
    name VARCHAR(100) UNIQUE NOT NULL
);

CREATE TABLE currencies (
    currency_id SERIAL PRIMARY KEY,
    code VARCHAR(3) UNIQUE NOT NULL,
    name VARCHAR(50)
);

-- 2. MAIN PARTITIONED TABLE (ՈՒՂՂՎԱԾ)

CREATE TABLE movies (
    movie_id SERIAL, 
    title TEXT NOT NULL,
    release_year INT NOT NULL,
    runtime_minutes INT CHECK (runtime_minutes > 0),
    plot TEXT,
    imdb_id VARCHAR(20) NOT NULL, 
    poster_url TEXT,
    content_rating_id INT REFERENCES content_ratings(rating_id),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    -- Partitioning Requirement: PK-ն և UNIQUE-ը պետք է պարունակեն release_year
    PRIMARY KEY (movie_id, release_year),
    UNIQUE (imdb_id, release_year) 
) PARTITION BY RANGE (release_year);

-- Partitions
CREATE TABLE movies_old PARTITION OF movies
    FOR VALUES FROM (MINVALUE) TO (2000);

CREATE TABLE movies_2000s PARTITION OF movies
    FOR VALUES FROM (2000) TO (2010);

CREATE TABLE movies_2010s PARTITION OF movies
    FOR VALUES FROM (2010) TO (2020);

CREATE TABLE movies_2020s PARTITION OF movies
    FOR VALUES FROM (2020) TO (MAXVALUE);

-- Indexes
CREATE INDEX idx_movies_title ON movies(title);
CREATE INDEX idx_movies_imdb ON movies(imdb_id); 


-- 3. EXTENSION TABLES

CREATE TABLE movie_financials (
    financial_id SERIAL PRIMARY KEY,
    movie_id INT NOT NULL,
    release_year INT NOT NULL,
    budget NUMERIC(15, 2),
    box_office NUMERIC(15, 2),
    currency_id INT REFERENCES currencies(currency_id),
    FOREIGN KEY (movie_id, release_year) REFERENCES movies(movie_id, release_year) ON DELETE CASCADE
);

CREATE TABLE movie_ratings (
    rating_stats_id SERIAL PRIMARY KEY,
    movie_id INT NOT NULL,
    release_year INT NOT NULL,
    imdb_score NUMERIC(3, 1) CHECK (imdb_score >= 0 AND imdb_score <= 10),
    imdb_votes INT,
    FOREIGN KEY (movie_id, release_year) REFERENCES movies(movie_id, release_year) ON DELETE CASCADE
);


-- 4. JUNCTION TABLES 

DROP TABLE IF EXISTS movie_genres CASCADE;
DROP TABLE IF EXISTS movie_crew CASCADE;
DROP TABLE IF EXISTS movie_languages CASCADE;
DROP TABLE IF EXISTS movie_countries CASCADE;

CREATE TABLE movie_genres (
    movie_id INT,
    release_year INT,
    genre_id INT REFERENCES genres(genre_id) ON DELETE CASCADE,
    PRIMARY KEY (movie_id, release_year, genre_id),
    FOREIGN KEY (movie_id, release_year) REFERENCES movies(movie_id, release_year) ON DELETE CASCADE
);

CREATE TABLE movie_crew (
    movie_id INT,
    release_year INT,
    person_id INT REFERENCES people(person_id) ON DELETE CASCADE,
    role_id INT REFERENCES roles(role_id),
    PRIMARY KEY (movie_id, release_year, person_id, role_id),
    FOREIGN KEY (movie_id, release_year) REFERENCES movies(movie_id, release_year) ON DELETE CASCADE
);

CREATE TABLE movie_languages (
    movie_id INT,
    release_year INT,
    language_id INT REFERENCES languages(language_id) ON DELETE CASCADE,   
   PRIMARY KEY (movie_id, release_year, language_id),
    FOREIGN KEY (movie_id, release_year) REFERENCES movies(movie_id, release_year) ON DELETE CASCADE
);

CREATE TABLE movie_countries (
    movie_id INT,
    release_year INT,
    country_id INT REFERENCES countries(country_id) ON DELETE CASCADE,
    PRIMARY KEY (movie_id, release_year, country_id),
    FOREIGN KEY (movie_id, release_year) REFERENCES movies(movie_id, release_year) ON DELETE CASCADE
);
-- 1 Գտնել յուրաքանչյուր ժանրի Top 3 ֆիլմերը (ներառյալ հավասար միավորները)
WITH GenreStats AS (
    SELECT 
        g.name AS genre_name,
        m.title,
        m.release_year,
        r.imdb_score,
        -- DENSE_RANK. Հաշվում է դիրքը՝ պահպանելով հաջորդականությունը (1, 1, 2...)
        DENSE_RANK() OVER (
            PARTITION BY g.name       -- Խմբավորում ենք ըստ Ժանրի
            ORDER BY r.imdb_score DESC -- Դասավորում ենք ըստ Ռեյտինգի
        ) as rank_in_genre
    FROM movies m
    JOIN movie_ratings r ON m.movie_id = r.movie_id AND m.release_year = r.release_year
    JOIN movie_genres mg ON m.movie_id = mg.movie_id AND m.release_year = mg.release_year
    JOIN genres g ON mg.genre_id = g.genre_id
    WHERE r.imdb_score IS NOT NULL
)
SELECT * FROM GenreStats
WHERE rank_in_genre <= 3 -- Ֆիլտրում ենք լավագույն եռյակը
ORDER BY genre_name, rank_in_genre;

-- 2 Տարեկան եկամուտը և աճը նախորդ տարվա համեմատ
WITH YearlyRevenue AS (
    -- CTE. Հաշվում ենք ընդհանուր եկամուտը ըստ տարիների
    SELECT 
        m.release_year,
        SUM(f.box_office) as total_box_office
    FROM movies m
    JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
    WHERE f.box_office IS NOT NULL
    GROUP BY m.release_year
)
SELECT 
    release_year,
    total_box_office,
    -- LAG. Վերցնում է նախորդ տողի (տարվա) արժեքը
    LAG(total_box_office) OVER (ORDER BY release_year) as previous_year_box_office,
    -- Հաշվում ենք աճը (Ընթացիկ - Նախորդ)
    total_box_office - LAG(total_box_office) OVER (ORDER BY release_year) as revenue_growth
FROM YearlyRevenue
ORDER BY release_year DESC;

-- 3 Ռեժիսորի կարիերայի կուտակային եկամուտը (Running Total)
SELECT 
    m.release_year,
    m.title,
    f.box_office,
    -- Running Total. Գումարում է ընթացիկ ֆիլմի եկամուտը նախորդ բոլորի հետ
    SUM(f.box_office) OVER (
        ORDER BY m.release_year 
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) as career_running_total
FROM people p
JOIN movie_crew mc ON p.person_id = mc.person_id
JOIN roles ro ON mc.role_id = ro.role_id
JOIN movies m ON mc.movie_id = m.movie_id AND mc.release_year = m.release_year
JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
WHERE ro.name = 'Director' 
  AND p.full_name = 'Woody Allen' 
ORDER BY m.release_year;

-- 4 Top 10 ռեժիսորներ՝ ըստ նկարահանած ֆիլմերի քանակի (միայն եկամտի տվյալ ունեցողները)
SELECT 
    p.full_name,
    COUNT(m.movie_id) as movie_count_with_money, -- Ֆիլմերի քանակ
    SUM(f.box_office) as total_career_box_office -- Կարիերայի ընդհանուր եկամուտ
FROM people p
JOIN movie_crew mc ON p.person_id = mc.person_id
JOIN roles ro ON mc.role_id = ro.role_id
JOIN movies m ON mc.movie_id = m.movie_id AND mc.release_year = m.release_year
JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
WHERE ro.name = 'Director'
GROUP BY p.full_name
ORDER BY movie_count_with_money DESC
LIMIT 10;

-- 5 Ռեժիսոր և Դերասան զույգեր, ովքեր ամենաշատն են համագործակցել
SELECT 
    d.full_name AS director_name,
    a.full_name AS actor_name,
    COUNT(*) AS collaborations_count,
    -- Հավաքում է ֆիլմերի անունները մեկ տողում (ստորակետով բաժանված)
    STRING_AGG(m.title, ', ') AS movie_list 
FROM movie_crew cd -- Crew Director
JOIN movie_crew ca ON cd.movie_id = ca.movie_id -- Self-Join. Նույն ֆիլմի վրա աշխատողներ
JOIN people d ON cd.person_id = d.person_id     -- Director-ի անունը
JOIN people a ON ca.person_id = a.person_id     -- Actor-ի անունը
JOIN movies m ON cd.movie_id = m.movie_id AND cd.release_year = m.release_year
WHERE cd.role_id = (SELECT role_id FROM roles WHERE name = 'Director') 
  AND ca.role_id = (SELECT role_id FROM roles WHERE name = 'Actor')
  AND d.person_id != a.person_id -- Բացառում ենք, երբ ռեժիսորը խաղում է իր իսկ ֆիլմում
GROUP BY d.full_name, a.full_name
HAVING COUNT(*) >= 3 -- Թողնում ենք միայն 3+ համագործակցությունները
ORDER BY collaborations_count DESC
LIMIT 10;

-- 6 Ամենաբազմաժանր դերասանները (ովքեր խաղացել են ամենաշատ տարբեր ժանրերում)
SELECT 
    p.full_name,
    COUNT(DISTINCT g.genre_id) AS unique_genres_count, -- Հաշվում է ունիկալ ժանրերի քանակը
    STRING_AGG(DISTINCT g.name, ', ') AS genre_list    -- Հավաքում է ժանրերի անունները մեկ տողում
FROM people p
JOIN movie_crew mc ON p.person_id = mc.person_id
JOIN roles ro ON mc.role_id = ro.role_id
JOIN movie_genres mg ON mc.movie_id = mg.movie_id
JOIN genres g ON mg.genre_id = g.genre_id
WHERE ro.name = 'Actor'
GROUP BY p.person_id, p.full_name
HAVING COUNT(DISTINCT g.genre_id) >= 5 -- Թողնում ենք միայն 5+ ժանրում խաղացածներին
ORDER BY unique_genres_count DESC
LIMIT 10;

-- 7 Ամենաարդյունավետ ֆիլմերը (1 րոպեի բերած եկամուտը)
SELECT 
    m.title,
    m.release_year,
    m.runtime_minutes,
    f.box_office,
    -- Հաշվում ենք $ per minute. NULLIF-ը պաշտպանում է 0-ի բաժանման սխալից
    ROUND(f.box_office / NULLIF(m.runtime_minutes, 0), 2) AS revenue_per_minute
FROM movies m
JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
WHERE m.runtime_minutes > 30 -- Հանում ենք շատ կարճ ֆիլմերը (տվյալների սխալից խուսափելու համար)
  AND f.box_office IS NOT NULL
ORDER BY revenue_per_minute DESC
LIMIT 10;

-- 8 Ստուգել հարցման կատարման պլանը (Optimization / Debugging)
EXPLAIN -- Ցույց է տալիս, թե բազան ոնց է փնտրելու տվյալը (օրինակ՝ Index-ով, թե՞ ամբողջը կարդալով), առանց հարցումը կատարելու
SELECT * FROM movies 
WHERE release_year = 2023;

-- 9 Ամենաշատ նկարահանված ժանրը՝ ըստ տասնամյակների
WITH GenreStats AS (
    SELECT 
        -- 1. Տարեթիվը վերածում ենք տասնամյակի (օր. 1994 -> 1990)
        (FLOOR(m.release_year / 10) * 10)::INT AS decade,
        g.name AS genre_name,
        COUNT(*) AS movie_count
    FROM movies m
    JOIN movie_genres mg ON m.movie_id = mg.movie_id AND m.release_year = mg.release_year
    JOIN genres g ON mg.genre_id = g.genre_id
    WHERE m.release_year >= 1960
    GROUP BY (FLOOR(m.release_year / 10) * 10)::INT, g.name
),
RankedGenres AS (
    SELECT 
        decade,
        genre_name,
        movie_count,
        -- 2. Դասակարգում ենք ժանրերը ամեն տասնամյակի ներսում (ըստ քանակի)
        RANK() OVER (PARTITION BY decade ORDER BY movie_count DESC) as rank_in_decade
    FROM GenreStats
)
SELECT decade, genre_name, movie_count
FROM RankedGenres
WHERE rank_in_decade = 1 -- 3. Թողնում ենք միայն առաջատար ժանրը
ORDER BY decade DESC;

-- 10 Համեմատել Կարճամետրաժ (Short) և Լիամետրաժ (Feature) ֆիլմերի վիճակագրությունը
SELECT 
    -- 1. Դասակարգում. Եթե ժանրի մեջ կա "Short", համարում ենք կարճամետրաժ
    CASE 
        WHEN g.name ILIKE '%Short%' THEN 'Short Film' -- ILIKE-ը մեծատառ/փոքրատառ հաշվի չի առնում
        ELSE 'Feature Film'
    END AS movie_type,
    
    COUNT(DISTINCT m.movie_id) AS total_movies,      -- Ընդհանուր քանակ
    ROUND(AVG(m.runtime_minutes), 1) AS avg_runtime, -- Միջին տևողություն
    ROUND(AVG(r.imdb_score), 2) AS avg_imdb_score,   -- Միջին ռեյտինգ
    ROUND(AVG(r.imdb_votes), 0) as avg_votes         -- Միջին ձայների քանակ
    
FROM movies m
JOIN movie_genres mg ON m.movie_id = mg.movie_id AND m.release_year = mg.release_year
JOIN genres g ON mg.genre_id = g.genre_id
JOIN movie_ratings r ON m.movie_id = r.movie_id AND m.release_year = r.release_year

GROUP BY 
    -- 2. Խմբավորում ենք (Short vs Feature)
    CASE 
        WHEN g.name ILIKE '%Short%' THEN 'Short Film'
        ELSE 'Feature Film'
    END
ORDER BY total_movies DESC;

-- 11 Ամենակայուն ռեժիսորները (ում ֆիլմերի որակը կտրուկ չի տատանվում)
SELECT 
    p.full_name,
    COUNT(m.movie_id) as total_movies,
    ROUND(AVG(r.imdb_score), 2) as avg_rating,
    -- STDDEV (Ստանդարտ շեղում). Ինչքան փոքր է թիվը, այնքան կայուն է ռեժիսորը
    ROUND(STDDEV(r.imdb_score), 2) as rating_consistency_score
FROM people p
JOIN movie_crew mc ON p.person_id = mc.person_id
JOIN roles ro ON mc.role_id = ro.role_id
JOIN movies m ON mc.movie_id = m.movie_id AND mc.release_year = m.release_year
JOIN movie_ratings r ON m.movie_id = r.movie_id AND m.release_year = r.release_year
WHERE ro.name = 'Director'
GROUP BY p.full_name
HAVING COUNT(m.movie_id) >= 4 -- Ֆիլտր. Միայն 4+ ֆիլմ ունեցողները
ORDER BY rating_consistency_score ASC -- ASC. Ամենափոքր շեղում ունեցողները (ամենակայունները) վերևում
LIMIT 10;

-- 12 Ամենաերկար կարիերա ունեցող դերասանները (Career Longevity)
SELECT 
    p.full_name,
    MIN(m.release_year) as career_start, -- Առաջին ֆիլմը
    MAX(m.release_year) as career_end,   -- Վերջին ֆիլմը
    -- Տևողությունը = Վերջին տարի - Առաջին տարի
    (MAX(m.release_year) - MIN(m.release_year)) as career_duration_years,
    COUNT(m.movie_id) as movies_count
FROM people p
JOIN movie_crew mc ON p.person_id = mc.person_id
JOIN roles ro ON mc.role_id = ro.role_id
JOIN movies m ON mc.movie_id = m.movie_id AND mc.release_year = m.release_year
WHERE ro.name = 'Actor'
GROUP BY p.person_id, p.full_name
HAVING (MAX(m.release_year) - MIN(m.release_year)) > 20 -- Ֆիլտր. Միայն 20+ տարվա ստաժ ունեցողները
ORDER BY career_duration_years DESC
LIMIT 10;

-- 13 «Որակ և Եկամուտ». Ֆիլմեր, որոնք և՛ սիրված են, և՛ եկամտաբեր
SELECT 
    m.title,
    m.release_year,
    r.imdb_score,
    -- TO_CHAR. Գումարը ֆորմատավորում է գեղեցիկ տեսքի (օր. $20,000,000)
    TO_CHAR(f.box_office, 'FM$999,999,999,999') as revenue
FROM movies m
JOIN movie_ratings r ON m.movie_id = r.movie_id AND m.release_year = r.release_year
JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
WHERE r.imdb_score >= 7.0       -- Ֆիլտր. Ռեյտինգը բարձր է 7-ից
  AND f.box_office >= 20000000  -- Ֆիլտր. Եկամուտը մեծ է 20 մլն-ից
ORDER BY r.imdb_score DESC, f.box_office DESC;

-- 14 Գտնել ամբողջ բազայի մաքսիմումները (անկախ ֆիլմից)
SELECT 
    -- 1. Ռեյտինգի մասը
    t1.title AS best_rated_movie,
    t1.imdb_score AS max_rating,
    
    -- 2. Փողի մասը
    t2.title AS highest_grossing_movie,
    t2.box_office AS max_box_office
FROM 
    -- Գտնում ենք ամենաբարձր ռեյտինգով ֆիլմը
    (SELECT m.title, r.imdb_score 
     FROM movie_ratings r
     JOIN movies m ON m.movie_id = r.movie_id AND m.release_year = r.release_year
     ORDER BY r.imdb_score DESC 
     LIMIT 1) t1,

    -- Գտնում ենք ամենաշատ փող աշխատած ֆիլմը
    (SELECT m.title, f.box_office 
     FROM movie_financials f
     JOIN movies m ON m.movie_id = f.movie_id AND m.release_year = f.release_year
     ORDER BY f.box_office DESC 
     LIMIT 1) t2;

-- 15 «Հաջողության Ինդեքս». Որակի և Եկամտի բալանսը (Custom Metric)
SELECT 
    m.title,
    r.imdb_score,
    TO_CHAR(f.box_office, 'FM$999,999,999') as revenue,
    -- Հաշվում ենք ինդեքսը. (Ռեյտինգ * 10) + (Միլիոնավոր $)
    -- Սա թույլ է տալիս համեմատել փողն ու գնահատականը մեկ թվի մեջ
    ROUND((r.imdb_score * 10) + (f.box_office / 1000000), 2) as success_index
FROM movies m
JOIN movie_ratings r ON m.movie_id = r.movie_id AND m.release_year = r.release_year
JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
WHERE f.box_office IS NOT NULL
ORDER BY success_index DESC
LIMIT 10;

-- 16 «Հիթերի Գործակից». Ռեժիսորի ֆիլմերի քանի՞ %-ն է հաջողված (> 7.0)
SELECT 
    p.full_name,
    COUNT(*) as total_movies,
    -- SUM(CASE...). Հաշվում է միայն այն ֆիլմերը, որոնց ռեյտինգը > 7 է (եթե ճիշտ է՝ 1, եթե չէ՝ 0)
    SUM(CASE WHEN r.imdb_score > 7.0 THEN 1 ELSE 0 END) as hits_count,
    
    -- Հաշվում ենք %-ը. (Հաջողվածներ / Ընդհանուր) * 100
    -- ::NUMERIC-ը պարտադիր է, որպեսզի բաժանումը տասնորդական ստացվի (ոչ թե 0)
    ROUND((SUM(CASE WHEN r.imdb_score > 7.0 THEN 1 ELSE 0 END)::NUMERIC / COUNT(*)) * 100, 1) as hit_percentage
FROM people p
JOIN movie_crew mc ON p.person_id = mc.person_id
JOIN roles ro ON mc.role_id = ro.role_id
JOIN movies m ON mc.movie_id = m.movie_id AND mc.release_year = m.release_year
JOIN movie_ratings r ON m.movie_id = r.movie_id AND m.release_year = r.release_year
WHERE ro.name = 'Director'
GROUP BY p.full_name
HAVING COUNT(*) >= 5 -- Ֆիլտր. Մինիմում 5 ֆիլմ ունեցողները
ORDER BY hit_percentage DESC
LIMIT 10;

-- 17 ԱՄՆ-ից դուրս ամենաշատ եկամուտ ունեցող երկրները
SELECT 
    c.name AS country,
    COUNT(DISTINCT m.movie_id) as movie_count,
    ROUND(AVG(r.imdb_score), 2) as avg_country_rating,
    SUM(f.box_office) as total_box_office
FROM countries c
JOIN movie_countries mc ON c.country_id = mc.country_id
JOIN movies m ON mc.movie_id = m.movie_id AND mc.release_year = m.release_year
LEFT JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
LEFT JOIN movie_ratings r ON m.movie_id = r.movie_id AND m.release_year = r.release_year
WHERE c.name NOT LIKE '%USA%' AND c.name NOT LIKE '%United States%' -- Հանում ենք ԱՄՆ-ն
GROUP BY c.name
ORDER BY total_box_office DESC NULLS LAST -- NULLS LAST. Եթե եկամուտ չկա (NULL), գցում է ցուցակի վերջը
LIMIT 10;

-- 18 Որոշել ամենաեկամտաբեր ժանրերը (միջին հաշվով)
SELECT 
    g.name,
    COUNT(m.movie_id) as movies_analyzed,
    -- TO_CHAR. Եկամուտը դարձնում ենք ընթեռնելի ($...)
    TO_CHAR(AVG(f.box_office), 'FM$999,999,999') as avg_box_office_per_movie
FROM genres g
JOIN movie_genres mg ON g.genre_id = mg.genre_id
JOIN movies m ON mg.movie_id = m.movie_id AND mg.release_year = m.release_year
JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
GROUP BY g.name
HAVING COUNT(m.movie_id) > 10 -- Ֆիլտր. Հանում ենք հազվադեպ ժանրերը (վիճակագրական ճշգրտության համար)
ORDER BY AVG(f.box_office) DESC
LIMIT 10;

-- 19 Ստեղծել View (Վիրտուալ աղյուսակ)՝ ժանրերի վիճակագրությունը հեշտ օգտագործելու համար
CREATE OR REPLACE VIEW v_genre_performance AS
SELECT 
    g.name AS genre_name,
    COUNT(m.movie_id) AS total_movies,
    ROUND(AVG(r.imdb_score), 2) AS avg_rating,
    SUM(f.box_office) AS total_revenue
FROM genres g
JOIN movie_genres mg ON g.genre_id = mg.genre_id
JOIN movies m ON mg.movie_id = m.movie_id AND mg.release_year = m.release_year
-- LEFT JOIN. Կարևոր է. ֆիլմը հաշվվում է, նույնիսկ եթե բազայում չունի ռեյտինգ կամ եկամուտ
LEFT JOIN movie_ratings r ON m.movie_id = r.movie_id AND m.release_year = r.release_year
LEFT JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
GROUP BY g.name;

--20 Ֆունկցիա. Հաշվում է ռեժիսորի ընդհանուր եկամուտը (ըստ անվան)
CREATE OR REPLACE FUNCTION get_director_revenue(director_name TEXT) 
RETURNS NUMERIC AS $$
DECLARE
    total_rev NUMERIC;
BEGIN
    -- INTO. Հաշվարկված գումարը պահում ենք փոփոխականի մեջ
    SELECT SUM(f.box_office) INTO total_rev
    FROM people p
    JOIN movie_crew mc ON p.person_id = mc.person_id
    JOIN movies m ON mc.movie_id = m.movie_id AND mc.release_year = m.release_year
    JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
    JOIN roles r ON mc.role_id = r.role_id
    -- ILIKE. Փնտրում է անունը՝ անկախ մեծատառ/փոքրատառից և մասնակի համընկնումով
    WHERE p.full_name ILIKE '%' || director_name || '%' 
      AND r.name = 'Director';
      
    -- COALESCE. Եթե արդյունքը NULL է (ֆիլմ/եկամուտ չկա), վերադարձնում է 0
    RETURN COALESCE(total_rev, 0);
END;
$$ LANGUAGE plpgsql;

-- Կանչում ենք մեր սարքած View-ն
SELECT * FROM v_genre_performance
ORDER BY total_revenue DESC NULLS LAST;

-- Փորձենք 'Woody Allen'-ի վրա 
SELECT get_director_revenue('Woody Allen');

-- 21. GAP FILLER: Unused Genres (RIGHT JOIN demonstration)
-- Business Context: Identify genres that have no movies associated with them.
SELECT 
    g.name AS genre_name,
    m.title AS example_movie
FROM movie_genres mg
JOIN movies m ON mg.movie_id = m.movie_id AND mg.release_year = m.release_year
RIGHT JOIN genres g ON mg.genre_id = g.genre_id -- Վերցնում ենք բոլոր ժանրերը (աջ աղյուսակից)
WHERE m.movie_id IS NULL; -- Պահում ենք միայն նրանք, որոնք ֆիլմ չունեն (NULL են)
--21Ր
SELECT 
    m.title,
    f.box_office
FROM movie_financials f
-- RIGHT JOIN. Վերցնում ենք աջ կողմի (movies) բոլոր տողերը, անկախ նրանից՝ ձախում (financials) կա, թե չէ
RIGHT JOIN movies m ON f.movie_id = m.movie_id AND f.release_year = m.release_year
WHERE f.financial_id IS NULL; -- Ֆիլտրում ենք միայն նրանք, որոնք փող չունեն

-- 22. GAP FILLER: Audit & Date Analysis
-- Business Context: Check when people were added to the DB (by Hour) to analyze system usage.
SELECT 
    p.full_name,
    p.created_at,
    -- Առանձնացնում է միայն ժամը (օրինակ՝ 14, 09), որ հասկանանք ակտիվ ժամերը
    EXTRACT(HOUR FROM p.created_at) as entry_hour, 
    -- Համարակալում է տողերը՝ սկսած ամենաթարմ գրանցումից (DESC = նորը վերևում)
    ROW_NUMBER() OVER (ORDER BY p.created_at DESC) as entry_sequence
FROM people p
LIMIT 5; -- Ցույց է տալիս միայն վերջին 5 գրանցված մարդկանց

-- 23. PERFORMANCE: Explain Plan for Index Scan
-- Business Context: Verify that searching by Movie Title uses the optimized B-Tree Index.
EXPLAIN ANALYZE 
SELECT * FROM movies 
WHERE title = 'Inception';


--24 Risky but profitable» ֆիլմեր
--Ցածր ռեյտինգ, բայց մեծ եկամուտ
select
    m.title,
    r.imdb_score,
    f.box_office
from movies m
join movie_ratings r on m.movie_id = r.movie_id and m.release_year = r.release_year
join movie_financials f on m.movie_id = f.movie_id and m.release_year = f.release_year
where r.imdb_score < 6
order by f.box_office desc
limit 10;
-- 25. ANALYTICS: Revenue by Language
SELECT 
    l.name AS language_name,
    COUNT(m.movie_id) AS movies_count,
    SUM(f.box_office) AS total_revenue
FROM movies m
-- Միանում ենք ֆինանսներին (Budget/Box Office)
JOIN movie_financials f ON m.movie_id = f.movie_id AND m.release_year = f.release_year
-- Միանում ենք լեզուների կապող աղյուսակին
JOIN movie_languages ml ON m.movie_id = ml.movie_id AND m.release_year = ml.release_year
-- Միանում ենք բուն լեզուների բառարանին
JOIN languages l ON ml.language_id = l.language_id
WHERE f.box_office IS NOT NULL
GROUP BY l.name
ORDER BY total_revenue DESC
LIMIT 5;
--26
-- Բնօրինակ հարցում
EXPLAIN ANALYZE 
SELECT 
    d.full_name AS director_name,
    a.full_name AS actor_name,
    COUNT(*) AS collaborations_count,
    STRING_AGG(m.title, ', ') AS movie_list 
FROM movie_crew cd
JOIN movie_crew ca ON cd.movie_id = ca.movie_id 
    AND cd.release_year = ca.release_year
JOIN people d ON cd.person_id = d.person_id
JOIN people a ON ca.person_id = a.person_id
JOIN movies m ON cd.movie_id = m.movie_id 
    AND cd.release_year = m.release_year
WHERE cd.role_id = (SELECT role_id FROM roles WHERE name = 'Director')
  AND ca.role_id = (SELECT role_id FROM roles WHERE name = 'Actor')
  AND d.person_id != a.person_id
GROUP BY d.full_name, a.full_name
HAVING COUNT(*) >= 3
ORDER BY collaborations_count DESC
LIMIT 10;
