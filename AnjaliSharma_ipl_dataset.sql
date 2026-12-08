/* =====================================================================
   RCB IPL STRATEGY — STUDENT ANSWER TEMPLATE
   ===================================================================== */

USE ipl;
 
/* ---------------------------------------------------------------------
   SETUP NOTES (read first)
   * RCB = Team_Id 2 ('Royal Challengers Bangalore').
   * The dataset only holds ball-by-ball data for 4 seasons: 2013-2016
     (Season_Id 6-9). So "1st season" = 2013 and "last 4 seasons" = all four.
   * Table is called Matches (the brief calls it "Match").
   * "Credited wicket" = dismissal credited to the bowler, i.e. Kind_Out NOT IN
     (3 run out, 5 retired hurt, 9 obstructing the field).
   * "Balls faced" excludes wides (a wide is not a ball faced by the batsman).
   --------------------------------------------------------------------- */
 
-- Reusable view: every legal ball faced (wides removed) with season / venue.
DROP VIEW IF EXISTS v_legal_balls;
CREATE VIEW v_legal_balls AS
SELECT b.*, m.Season_Id, m.Venue_Id, s.Season_Year
FROM Ball_by_Ball b
JOIN Matches m ON m.Match_Id = b.Match_Id
JOIN Season  s ON s.Season_Id = m.Season_Id
LEFT JOIN Extra_Runs e ON e.Match_Id = b.Match_Id AND e.Over_Id = b.Over_Id
                      AND e.Ball_Id = b.Ball_Id  AND e.Innings_No = b.Innings_No
WHERE e.Extra_Type_Id IS NULL OR e.Extra_Type_Id <> 2;
 
-- Reusable view: every credited wicket with the bowler, match and venue.
DROP VIEW IF EXISTS v_bowler_wickets;
CREATE VIEW v_bowler_wickets AS
SELECT b.Bowler, b.Match_Id, b.Team_Bowling, m.Season_Id, m.Venue_Id, w.Kind_Out
FROM Wicket_Taken w
JOIN Ball_by_Ball b ON b.Match_Id=w.Match_Id AND b.Over_Id=w.Over_Id
                   AND b.Ball_Id=w.Ball_Id AND b.Innings_No=w.Innings_No
JOIN Matches m ON m.Match_Id = b.Match_Id
WHERE w.Kind_Out NOT IN (3,5,9);
 
-- Per-batsman and per-bowler per-match averages (used by O6, O7, O8)
DROP VIEW IF EXISTS v_bat_avg;
CREATE VIEW v_bat_avg AS
SELECT p.Player_Id, p.Player_Name,
       SUM(COALESCE(b.Runs_Scored,0))              AS total_runs,
       COUNT(DISTINCT b.Match_Id)                AS matches,
       ROUND(SUM(COALESCE(b.Runs_Scored,0))/COUNT(DISTINCT b.Match_Id),2) AS avg_runs_per_match
FROM Ball_by_Ball b JOIN Player p ON p.Player_Id = b.Striker
GROUP BY p.Player_Id, p.Player_Name;
 
DROP VIEW IF EXISTS v_bowl_avg;
CREATE VIEW v_bowl_avg AS
SELECT p.Player_Id, p.Player_Name, w.total_wickets, bm.matches,
       ROUND(w.total_wickets/bm.matches,2) AS avg_wickets_per_match
FROM (SELECT Bowler, COUNT(*) total_wickets FROM v_bowler_wickets GROUP BY Bowler) w
JOIN (SELECT Bowler, COUNT(DISTINCT Match_Id) matches FROM Ball_by_Ball GROUP BY Bowler) bm
     ON bm.Bowler = w.Bowler
JOIN Player p ON p.Player_Id = w.Bowler;
 


/* =====================================================================
   OBJECTIVE QUESTIONS
   ===================================================================== */

-- O1.
-- List the different dtypes of columns in table "ball_by_ball" (using
-- information schema)
SELECT COLUMN_NAME, DATA_TYPE, IS_NULLABLE, COLUMN_KEY 
FROM information_schema.COLUMNS 
WHERE TABLE_SCHEMA = 'ipl' AND TABLE_NAME = 'Ball_by_Ball' 
ORDER BY ORDINAL_POSITION; 


-- O2.
-- What is the total number of runs scored in 1st season by RCB (bonus: also
-- include the extra runs using the extra runs table)
WITH first_season AS (SELECT MIN(Season_Id) AS sid FROM Matches), 
bat AS ( 
  SELECT SUM(IFNULL(b.Runs_Scored,0)) AS bat_runs 
  FROM Ball_by_Ball b JOIN Matches m ON m.Match_Id = b.Match_Id 
  WHERE b.Team_Batting = 2 AND m.Season_Id = (SELECT sid FROM first_season)), 
ext AS ( 
   SELECT COALESCE(SUM(e.Extra_Runs), 0) AS extra_runs
  FROM Extra_Runs e 
  JOIN Ball_by_Ball b ON b.Match_Id=e.Match_Id AND b.Over_Id=e.Over_Id 
                     AND b.Ball_Id=e.Ball_Id AND b.Innings_No=e.Innings_No 
  JOIN Matches m ON m.Match_Id = b.Match_Id 
  WHERE b.Team_Batting = 2 AND m.Season_Id = (SELECT sid FROM first_season)) 
SELECT bat_runs, extra_runs, bat_runs + extra_runs AS total_with_extras 
FROM bat, ext;
                 



-- O3.
-- How many players were more than the age of 25 during season 2014?
SELECT COUNT(DISTINCT p.Player_Id) AS players_over_25_in_2014
FROM Player_Match pm
JOIN Matches m
    ON m.Match_Id = pm.Match_Id
JOIN Season s
    ON s.Season_Id = m.Season_Id
JOIN Player p
    ON p.Player_Id = pm.Player_Id
WHERE s.Season_Year = 2014
  AND TIMESTAMPDIFF(
        YEAR,
        p.DOB,
        (
            SELECT MIN(m2.Match_Date)
            FROM Matches m2
            JOIN Season s2
                ON s2.Season_Id = m2.Season_Id
            WHERE s2.Season_Year = 2014
        )
      ) > 25;



-- O4.
-- How many matches did RCB win in 2013?
SELECT COUNT(*) AS rcb_win_2013
FROM Matches m
JOIN Season s ON s.Season_ID= m.Season_Id
WHERE s.Season_Year='2013' AND m.Match_Winner=2;


-- O5.
-- List the top 10 players according to their strike rate in the last 4
-- seasons



-- Top 10 strike rates in the last 4 seasons.
-- Wides are excluded (not a ball faced); minimum 100 balls faced.
SELECT
    p.Player_Name,
    SUM(b.Runs_Scored) AS runs,
    COUNT(*) AS balls_faced,
    ROUND(SUM(b.Runs_Scored) * 100.0 / COUNT(*), 2) AS strike_rate
FROM Ball_by_Ball b
JOIN Player p
    ON p.Player_Id = b.Striker
JOIN Matches m
    ON m.Match_Id = b.Match_Id
JOIN Season s
    ON s.Season_Id = m.Season_Id
LEFT JOIN Extra_Runs e
    ON e.Match_Id = b.Match_Id
   AND e.Over_Id = b.Over_Id
   AND e.Ball_Id = b.Ball_Id
   AND e.Innings_No = b.Innings_No
WHERE s.Season_Id IN (
    SELECT Season_Id
    FROM (
        SELECT DISTINCT m2.Season_Id
        FROM Matches m2
        ORDER BY m2.Season_Id DESC
        LIMIT 4
    ) AS last4
)
AND (e.Extra_Type_Id IS NULL OR e.Extra_Type_Id <> 2)
GROUP BY
    p.Player_Id,
    p.Player_Name
HAVING COUNT(*) >= 100
ORDER BY strike_rate DESC
LIMIT 10;

-- O6.
-- What are the average runs scored by each batsman considering all the
-- seasons?
SELECT Player_Name, total_runs, matches, avg_runs_per_match
FROM v_bat_avg
ORDER BY avg_runs_per_match DESC;



-- O7.
-- What are the average wickets taken by each bowler considering all the
-- seasons?
SELECT Player_Name, total_wickets, matches, avg_wickets_per_match 
FROM v_bowl_avg 
ORDER BY avg_wickets_per_match DESC; 



-- O8.
-- List all the players who have average runs scored greater than the overall
-- average and who have taken wickets greater than the overall average

SELECT bt.Player_Name, bt.avg_runs_per_match AS avg_runs, bw.avg_wickets_per_match AS avg_wkts 
FROM v_bat_avg bt 
JOIN v_bowl_avg bw ON bw.Player_Id = bt.Player_Id 
WHERE bt.avg_runs_per_match        > (SELECT AVG(avg_runs_per_match)    FROM v_bat_avg) 
  AND bw.avg_wickets_per_match     > (SELECT AVG(avg_wickets_per_match) FROM v_bowl_avg) 
ORDER BY avg_runs DESC;

-- O9.
-- Create a table rcb_record table that shows the wins and losses of RCB in an
-- individual venue.
 
DROP TABLE IF EXISTS rcb_record;
CREATE TABLE rcb_record AS
SELECT
    v.Venue_Id,
    v.Venue_Name,

    SUM(
        CASE
            WHEN m.Match_Winner = 2 THEN 1
            ELSE 0
        END
    ) AS Wins,

    SUM(
        CASE
            WHEN m.Match_Winner <> 2
             AND m.Match_Winner IS NOT NULL
            THEN 1
            ELSE 0
        END
    ) AS Losses

FROM Matches m
JOIN Venue v
    ON m.Venue_Id = v.Venue_Id

WHERE m.Team_1 = 2
   OR m.Team_2 = 2

GROUP BY v.Venue_Id, v.Venue_Name;
 
SELECT * FROM rcb_record ORDER BY wins DESC;


-- O10.
-- What is the impact of bowling style on wickets taken?
SELECT bs.Bowling_skill AS bowling_style, 
       COUNT(*)                                AS total_wickets, 
       COUNT(DISTINCT w.Bowler)                AS num_bowlers, 
       ROUND(COUNT(*) / COUNT(DISTINCT w.Bowler), 2) AS wickets_per_bowler 
FROM v_bowler_wickets w 
JOIN Player p ON p.Player_Id = w.Bowler 
JOIN Bowling_Style bs ON bs.Bowling_Id = p.Bowling_skill 
GROUP BY bs.Bowling_skill 
ORDER BY total_wickets DESC;  



-- O11.
-- Write the SQL query to provide a status of whether the performance of the
-- team is better than the previous year's performance on the basis of the
-- number of runs scored by the team in the season and the number of
-- wickets taken
USE ipl;
WITH runs AS ( 
  SELECT m.Season_Id, SUM(IFNULL(b.Runs_Scored,0) + IFNULL(e.Extra_Runs,0)) AS runs 
  FROM Ball_by_Ball b 
  JOIN Matches m ON m.Match_Id = b.Match_Id 
  LEFT JOIN Extra_Runs e ON e.Match_Id=b.Match_Id AND e.Over_Id=b.Over_Id 
                        AND e.Ball_Id=b.Ball_Id AND e.Innings_No=b.Innings_No 
  WHERE b.Team_Batting = 2 AND b.Innings_No IN (1,2) 
  GROUP BY m.Season_Id), 
wk AS ( 
  SELECT Season_Id, COUNT(*) AS wkts FROM v_bowler_wickets 
  WHERE Team_Bowling = 2 GROUP BY Season_Id), 
j AS ( 
  SELECT s.Season_Year, r.runs, w.wkts, 
         LAG(r.runs) OVER (ORDER BY s.Season_Year) AS prev_runs, 
         LAG(w.wkts) OVER (ORDER BY s.Season_Year) AS prev_wkts 
  FROM runs r JOIN wk w ON w.Season_Id = r.Season_Id 
  JOIN Season s ON s.Season_Id = r.Season_Id) 
SELECT Season_Year, runs, wkts, 
       runs - prev_runs AS runs_vs_prev, 
       wkts - prev_wkts AS wkts_vs_prev, 
       CASE WHEN prev_runs IS NULL THEN 'Baseline (first season)' 
            WHEN runs > prev_runs AND wkts > prev_wkts THEN 'Better' 
            WHEN runs < prev_runs AND wkts < prev_wkts THEN 'Worse' 
            ELSE 'Mixed' END AS performance_status 
FROM j ORDER BY Season_Year; 


-- O12.
-- Can you derive more KPIs for the team strategy?
-- KPI 1: RCB win % by season 
SELECT s.Season_Year, 
       COUNT(*) AS played, 
       SUM(m.Match_Winner = 2) AS wins, 
       ROUND(100 * SUM(m.Match_Winner = 2) / COUNT(*), 1) AS win_pct 
FROM Matches m JOIN Season s ON s.Season_Id = m.Season_Id 
WHERE m.Team_1 = 2 OR m.Team_2 = 2 
GROUP BY s.Season_Year ORDER BY s.Season_Year; 
 
-- KPI 2: boundary reliance - % of RCB runs from 4s and 6s 
SELECT ROUND(100 * SUM(CASE WHEN Runs_Scored IN (4,6) THEN Runs_Scored ELSE 0 END) 
             / SUM(COALESCE(Runs_Scored,0)), 1) AS pct_runs_from_boundaries 
FROM Ball_by_Ball WHERE Team_Batting = 2; 
 
-- KPI 3: top 5 RCB run-scorers 
SELECT p.Player_Name, SUM(IFNULL(b.Runs_Scored,0)) AS runs 
FROM Ball_by_Ball b JOIN Player p ON p.Player_Id = b.Striker 
WHERE b.Team_Batting = 2 
GROUP BY p.Player_Id, p.Player_Name 
ORDER BY runs DESC LIMIT 5; 


-- O13.
-- Using SQL, write a query to find out the average wickets taken by each
-- bowler in each venue. Also, rank bowlers within each venue based on their
-- average wickets.
WITH wicket_counts AS (
    SELECT
        Venue_Id,
        Bowler,
        COUNT(*) AS wickets
    FROM v_bowler_wickets
    GROUP BY Venue_Id, Bowler
),
match_counts AS (
    SELECT
        m.Venue_Id,
        b.Bowler,
        COUNT(DISTINCT b.Match_Id) AS matches
    FROM Ball_by_Ball b
    JOIN Matches m
        ON m.Match_Id = b.Match_Id
    GROUP BY m.Venue_Id, b.Bowler
),
bowler_venue_stats AS (
    SELECT
        v.Venue_Name,
        w.Bowler,
        w.wickets,
        ROUND(w.wickets * 1.0 / mc.matches, 2) AS avg_wickets
    FROM wicket_counts w
    JOIN match_counts mc
        ON mc.Venue_Id = w.Venue_Id
       AND mc.Bowler = w.Bowler
    JOIN Venue v
        ON v.Venue_Id = w.Venue_Id
)
SELECT
    Venue_Name,
    p.Player_Name,
    wickets,
    avg_wickets,
    RANK() OVER (
        PARTITION BY Venue_Name
        ORDER BY avg_wickets DESC
    ) AS venue_rank
FROM bowler_venue_stats s
JOIN Player p
    ON p.Player_Id = s.Bowler
ORDER BY Venue_Name, venue_rank;


-- O14.
-- Which of the given players have consistently performed well in past
-- seasons? (will you use any visualization to solve the problem)
-- Players who batted in all 4 seasons; consistency = high average, low std-dev. 
-- Visualisation: bar of avg_runs_per_season with a min-max (worst-best) range line. 
WITH ps AS ( 
  SELECT Striker, Season_Id, SUM(IFNULL(Runs_Scored,0)) AS runs 
  FROM v_legal_balls GROUP BY Striker, Season_Id) 
SELECT p.Player_Name, 
       COUNT(*)                     AS seasons_played, 
       ROUND(AVG(ps.runs),1)        AS avg_runs_per_season, 
       MIN(ps.runs)                 AS worst_season, 
       MAX(ps.runs)                 AS best_season, 
       ROUND(STDDEV_POP(ps.runs),1) AS runs_stddev 
FROM ps JOIN Player p ON p.Player_Id = ps.Striker 
GROUP BY p.Player_Id, p.Player_Name 
HAVING COUNT(*) = 4 
ORDER BY avg_runs_per_season DESC, runs_stddev ASC; 



-- O15.
-- Are there players whose performance is more suited to specific venues or
-- conditions? (how would you present this using charts?)
-- Min 60 balls at a venue. Visualisation: heat-map (player x venue, colour = strike rate). 
SELECT p.Player_Name, ve.Venue_Name, 
       SUM(v.Runs_Scored) AS runs, 
       COUNT(*)           AS balls, 
       ROUND(SUM(v.Runs_Scored) * 100 / COUNT(*), 2) AS strike_rate 
FROM v_legal_balls v 
JOIN Player p  ON p.Player_Id  = v.Striker 
JOIN Venue  ve ON ve.Venue_Id  = v.Venue_Id 
GROUP BY p.Player_Id, p.Player_Name, ve.Venue_Id, ve.Venue_Name 
HAVING COUNT(*) >= 60 
ORDER BY strike_rate DESC 
LIMIT 25; 



/* =====================================================================
   SUBJECTIVE QUESTIONS
   ===================================================================== */

-- S1.
-- How does the toss decision affect the result of the match? (which
-- visualizations could be used to present your answer better) And is the
-- impact limited to only specific venues?
-- OVERALL IMPACT OF TOSS DECISION
SELECT
    td.Toss_Name AS decision,
    COUNT(*) AS matches,
    SUM(m.Toss_Winner = m.Match_Winner) AS toss_winner_won,
    ROUND(
        100.0 * SUM(m.Toss_Winner = m.Match_Winner) / COUNT(*),
        1
    ) AS pct
FROM Matches m
JOIN Toss_Decision td
    ON td.Toss_Id = m.Toss_Decide
WHERE m.Match_Winner IS NOT NULL
  AND m.Toss_Winner IS NOT NULL
GROUP BY td.Toss_Name
ORDER BY td.Toss_Name;
-- Season wise analysis 
SELECT
    s.Season_Year,
    td.Toss_Name AS decision,
    COUNT(*) AS matches,
    ROUND(
        100.0 * SUM(m.Toss_Winner = m.Match_Winner) / COUNT(*),
        1
    ) AS toss_win_pct
FROM Matches m
JOIN Season s
    ON s.Season_Id = m.Season_Id
JOIN Toss_Decision td
    ON td.Toss_Id = m.Toss_Decide
WHERE m.Match_Winner IS NOT NULL
  AND m.Toss_Winner IS NOT NULL
GROUP BY
    s.Season_Year,
    td.Toss_Name
ORDER BY
    s.Season_Year,
    td.Toss_Name;


-- S2.
-- Suggest some of the players who would be best fit for the team.
-- 1-Best BATTERS
WITH dismissals AS (
    SELECT
        w.Player_Out AS Player_Id,
        COUNT(*) AS outs
    FROM Wicket_Taken w
    JOIN Matches m ON m.Match_Id = w.Match_Id
    JOIN Season s ON s.Season_Id = m.Season_Id
    WHERE s.Season_Year BETWEEN 2013 AND 2016
      AND w.Kind_Out <> 5
    GROUP BY w.Player_Out
),
batting AS (
    SELECT
        b.Striker AS Player_Id,
        SUM(IFNULL(b.Runs_Scored, 0)) AS total_runs,
        COUNT(*) AS balls
    FROM v_legal_balls b
    JOIN Matches m ON m.Match_Id = b.Match_Id
    JOIN Season s ON s.Season_Id = m.Season_Id
    WHERE s.Season_Year BETWEEN 2013 AND 2016
    GROUP BY b.Striker
    HAVING COUNT(*) >= 300
)
SELECT
    p.Player_Name,
    b.total_runs,
    b.balls,
    ROUND(100.0 * b.total_runs / b.balls, 1) AS strike_rate,
    ROUND(b.total_runs / NULLIF(d.outs, 0), 1) AS batting_average
FROM batting b
JOIN Player p ON p.Player_Id = b.Player_Id
LEFT JOIN dismissals d ON d.Player_Id = b.Player_Id
ORDER BY b.total_runs DESC
LIMIT 12;

-- BEST BOWLERS

WITH deliveries AS (
    SELECT
        b.Bowler AS Player_Id,
        b.Over_Id,
        IFNULL(b.Runs_Scored, 0)
            + IF(e.Extra_Type_Id IN (2, 4), e.Extra_Runs, 0)
            AS runs_conceded,
        CASE
            WHEN e.Extra_Type_Id IS NULL
              OR e.Extra_Type_Id NOT IN (2, 4)
            THEN 1 ELSE 0
        END AS legal_ball
    FROM Ball_by_Ball b
    JOIN Matches m ON m.Match_Id = b.Match_Id
    JOIN Season s ON s.Season_Id = m.Season_Id
    LEFT JOIN Extra_Runs e
        ON e.Match_Id = b.Match_Id
       AND e.Over_Id = b.Over_Id
       AND e.Ball_Id = b.Ball_Id
       AND e.Innings_No = b.Innings_No
    WHERE s.Season_Year BETWEEN 2013 AND 2016
      AND b.Innings_No IN (1, 2)
),
economy AS (
    SELECT
        Player_Id,
        SUM(runs_conceded) AS runs_given,
        SUM(legal_ball) AS legal_balls
    FROM deliveries
    GROUP BY Player_Id
    HAVING SUM(legal_ball) >= 300
),
wickets AS (
    SELECT
        bw.Bowler AS Player_Id,
        COUNT(*) AS total_wickets
    FROM v_bowler_wickets bw
    JOIN Matches m ON m.Match_Id = bw.Match_Id
    JOIN Season s ON s.Season_Id = m.Season_Id
    WHERE s.Season_Year BETWEEN 2013 AND 2016
    GROUP BY bw.Bowler
)
SELECT
    p.Player_Name,
    w.total_wickets,
    e.legal_balls,
    ROUND(6.0 * e.runs_given / NULLIF(e.legal_balls, 0), 2)
        AS economy_rate,
    ROUND(e.legal_balls / NULLIF(w.total_wickets, 0), 1)
        AS balls_per_wicket
FROM economy e
JOIN wickets w ON w.Player_Id = e.Player_Id
JOIN Player p ON p.Player_Id = e.Player_Id
WHERE w.total_wickets >= 20
ORDER BY w.total_wickets DESC, economy_rate ASC
LIMIT 12;


-- ALL ROUNDER 

WITH batting AS (
    SELECT
        b.Striker AS Player_Id,
        SUM(IFNULL(b.Runs_Scored, 0)) AS total_runs,
        COUNT(DISTINCT b.Match_Id) AS batting_matches
    FROM v_legal_balls b
    JOIN Matches m
        ON m.Match_Id = b.Match_Id
    JOIN Season s
        ON s.Season_Id = m.Season_Id
    WHERE s.Season_Year BETWEEN 2013 AND 2016
    GROUP BY b.Striker
    HAVING COUNT(DISTINCT b.Match_Id) >= 10
),
bowled AS (
    SELECT
        b.Bowler AS Player_Id,
        COUNT(DISTINCT b.Match_Id) AS bowling_matches
    FROM Ball_by_Ball b
    JOIN Matches m
        ON m.Match_Id = b.Match_Id
    JOIN Season s
        ON s.Season_Id = m.Season_Id
    WHERE s.Season_Year BETWEEN 2013 AND 2016
      AND b.Innings_No IN (1, 2)
    GROUP BY b.Bowler
    HAVING COUNT(DISTINCT b.Match_Id) >= 10
),
wickets AS (
    SELECT
        bw.Bowler AS Player_Id,
        COUNT(*) AS total_wickets
    FROM v_bowler_wickets bw
    JOIN Matches m
        ON m.Match_Id = bw.Match_Id
    JOIN Season s
        ON s.Season_Id = m.Season_Id
    WHERE s.Season_Year BETWEEN 2013 AND 2016
    GROUP BY bw.Bowler
),
allrounders AS (
    SELECT
        batting.Player_Id,
        batting.total_runs,
        batting.batting_matches,
        bowled.bowling_matches,
        IFNULL(wickets.total_wickets, 0) AS total_wickets,
        batting.total_runs * 1.0
            / batting.batting_matches AS runs_per_match,
        IFNULL(wickets.total_wickets, 0) * 1.0
            / bowled.bowling_matches AS wickets_per_match
    FROM batting
    JOIN bowled
        ON bowled.Player_Id = batting.Player_Id
    LEFT JOIN wickets
        ON wickets.Player_Id = batting.Player_Id
),
scored AS (
    SELECT
        allrounders.*,
        PERCENT_RANK() OVER (
            ORDER BY runs_per_match
        ) AS batting_percentile,
        PERCENT_RANK() OVER (
            ORDER BY wickets_per_match
        ) AS bowling_percentile
    FROM allrounders
)
SELECT
    p.Player_Name,
    a.total_runs,
    a.batting_matches,
    a.runs_per_match,
    a.total_wickets,
    a.bowling_matches,
    ROUND(a.wickets_per_match, 2) AS wickets_per_match,
    ROUND(
        100 * (
            a.batting_percentile + a.bowling_percentile
        ) / 2,
        1
    ) AS allrounder_score
FROM scored a
JOIN Player p
    ON p.Player_Id = a.Player_Id
ORDER BY
    allrounder_score DESC,
    runs_per_match DESC
LIMIT 8;



-- S3.
-- What are some of the parameters that should be focused on while selecting
-- the players?
-- Best batters (2013-16, >= 300 balls): runs, strike rate, average per dismissal 
WITH dis AS (SELECT Player_Out AS pid, COUNT(*) AS outs FROM Wicket_Taken 
             WHERE Kind_Out <> 5 GROUP BY Player_Out), 
bt AS (SELECT Striker AS pid, SUM(Runs_Scored) AS runs, COUNT(*) AS balls 
       FROM v_legal_balls GROUP BY Striker HAVING COUNT(*) >= 300) 
SELECT p.Player_Name, bt.runs, bt.balls, 
       ROUND(bt.runs*100/bt.balls,1) AS strike_rate, 
       ROUND(bt.runs/NULLIF(dis.outs,0),1) AS bat_avg 
FROM bt JOIN Player p ON p.Player_Id = bt.pid LEFT JOIN dis ON dis.pid = bt.pid 
ORDER BY bt.runs DESC LIMIT 12;


-- S4.
-- Which players offer versatility in their skills and can contribute
-- effectively with both bat and ball? (can you visualize the data for the
-- same)
WITH bat AS (SELECT Striker AS pid, SUM(IFNULL(Runs_Scored,0)) AS runs 
             FROM Ball_by_Ball GROUP BY Striker), 
bwl AS (SELECT Bowler AS pid, COUNT(*) AS wickets FROM v_bowler_wickets GROUP BY Bowler) 
SELECT p.Player_Name, bat.runs, bwl.wickets 
FROM bat JOIN bwl ON bwl.pid = bat.pid JOIN Player p ON p.Player_Id = bat.pid 
WHERE bat.runs >= 250 AND bwl.wickets >= 15 
ORDER BY bat.runs + 20*bwl.wickets DESC;   -- 1 wicket ~ 20 runs of value 


-- S5.
-- Are there players whose presence positively influences the morale and
-- performance of the team? (justify your answer using visualization)
-- Analysis: RCB win percentage with vs without each player.
-- Period: 2013–2016.
-- Eligibility: >= 10 matches with the player and >= 5 without.

WITH rcb_matches AS (
    SELECT
        m.Match_Id,
        CASE WHEN m.Match_Winner = 2 THEN 1 ELSE 0 END AS won
    FROM Matches m
    JOIN Season s
        ON s.Season_Id = m.Season_Id
    WHERE (m.Team_1 = 2 OR m.Team_2 = 2)
      AND s.Season_Year BETWEEN 2013 AND 2016
      AND m.Match_Winner IS NOT NULL
),

played AS (
    SELECT DISTINCT
        pm.Match_Id,
        pm.Player_Id
    FROM Player_Match pm
    JOIN rcb_matches rm
        ON rm.Match_Id = pm.Match_Id
    WHERE pm.Team_Id = 2
),

player_eligibility AS (
    SELECT
        pl.Player_Id
    FROM played pl
    GROUP BY pl.Player_Id
    HAVING COUNT(*) >= 10
),

player_match_status AS (
    SELECT
        pe.Player_Id,
        rm.Match_Id,
        rm.won,
        CASE
            WHEN pl.Player_Id IS NOT NULL THEN 1
            ELSE 0
        END AS present
    FROM player_eligibility pe
    CROSS JOIN rcb_matches rm
    LEFT JOIN played pl
        ON pl.Player_Id = pe.Player_Id
       AND pl.Match_Id = rm.Match_Id
),

player_results AS (
    SELECT
        p.Player_Id,
        p.Player_Name,

        SUM(pms.present) AS matches_with,

        ROUND(
            100.0 * SUM(pms.present * pms.won)
            / NULLIF(SUM(pms.present), 0),
            1
        ) AS win_pct_with,

        SUM(1 - pms.present) AS matches_without,

        ROUND(
            100.0 * SUM((1 - pms.present) * pms.won)
            / NULLIF(SUM(1 - pms.present), 0),
            1
        ) AS win_pct_without

    FROM player_match_status pms
    JOIN Player p
        ON p.Player_Id = pms.Player_Id
    GROUP BY p.Player_Id, p.Player_Name
)

SELECT
    Player_Name,
    matches_with,
    win_pct_with,
    matches_without,
    win_pct_without,
    ROUND(win_pct_with - win_pct_without, 1) AS diff
FROM player_results
WHERE matches_with >= 10
  AND matches_without >= 5
ORDER BY diff DESC;


-- S6.
-- What would you suggest to RCB before going to the mega auction?
-- Query 1: Compare RCB and league performance by match phase 

WITH extras AS ( 

    SELECT 

        Match_Id, 

        Over_Id, 

        Ball_Id, 

        Innings_No, 

        SUM(Extra_Runs) AS extra_runs, 

        MAX(CASE 

            WHEN Extra_Type_Id IN (2, 4) THEN 1 

            ELSE 0 

        END) AS illegal_delivery 

    FROM Extra_Runs 

    GROUP BY Match_Id, Over_Id, Ball_Id, Innings_No 

), 

delivery_data AS ( 

    SELECT 

        b.Match_Id, 

        b.Team_Batting, 

        b.Team_Bowling, 

        CASE 

            WHEN b.Over_Id <= 6 THEN 'Powerplay (1-6)' 

            WHEN b.Over_Id <= 15 THEN 'Middle (7-15)' 

            ELSE 'Death (16-20)' 

        END AS phase, 

        COALESCE(b.Runs_Scored, 0) 

            + COALESCE(e.extra_runs, 0) AS total_runs, 

        CASE 

            WHEN COALESCE(e.illegal_delivery, 0) = 1 THEN 0 

            ELSE 1 

        END AS legal_ball 

    FROM Ball_by_Ball b 

    JOIN Matches m 

        ON m.Match_Id = b.Match_Id 

    JOIN Season s 

        ON s.Season_Id = m.Season_Id 

    LEFT JOIN extras e 

        ON e.Match_Id = b.Match_Id 

       AND e.Over_Id = b.Over_Id 

       AND e.Ball_Id = b.Ball_Id 

       AND e.Innings_No = b.Innings_No 

    WHERE s.Season_Year BETWEEN 2013 AND 2016 

      AND b.Innings_No IN (1, 2) 

) 

SELECT 

    phase, 

    ROUND( 

        6.0 * SUM(CASE WHEN Team_Bowling = 2 

                       THEN total_runs ELSE 0 END) 

        / NULLIF(SUM(CASE WHEN Team_Bowling = 2 

                          THEN legal_ball ELSE 0 END), 0), 

        2 

    ) AS rcb_bowling_economy, 

    ROUND( 

        6.0 * SUM(CASE WHEN Team_Bowling <> 2 

                       THEN total_runs ELSE 0 END) 

        / NULLIF(SUM(CASE WHEN Team_Bowling <> 2 

                          THEN legal_ball ELSE 0 END), 0), 

        2 

    ) AS league_bowling_economy, 

    ROUND( 

        6.0 * SUM(CASE WHEN Team_Batting = 2 

                       THEN total_runs ELSE 0 END) 

        / NULLIF(SUM(CASE WHEN Team_Batting = 2 

                          THEN legal_ball ELSE 0 END), 0), 

        2 

    ) AS rcb_run_rate, 

    ROUND( 

        6.0 * SUM(CASE WHEN Team_Batting <> 2 

                       THEN total_runs ELSE 0 END) 

        / NULLIF(SUM(CASE WHEN Team_Batting <> 2 

                          THEN legal_ball ELSE 0 END), 0), 

        2 

    ) AS league_run_rate 

FROM delivery_data 

GROUP BY phase 

ORDER BY FIELD( 

    phase, 

    'Powerplay (1-6)', 

    'Middle (7-15)', 

    'Death (16-20)' 

); 

-- Dependency on a few batsmen: share of RCB runs 

-- Query 2: Find RCB's top run contributors 
WITH rcb_batter_runs AS ( 
 SELECT 
 b.Striker AS Player_Id, 
 SUM(COALESCE(b.Runs_Scored, 0)) AS runs 
 FROM Ball_by_Ball b 
 JOIN Matches m 
 ON m.Match_Id = b.Match_Id 
 JOIN Season s 
 ON s.Season_Id = m.Season_Id 
 WHERE b.Team_Batting = 2 
 AND s.Season_Year BETWEEN 2013 AND 2016 
 GROUP BY b.Striker 
) 
SELECT 
 p.Player_Name, 
 r.runs, 
 ROUND( 
 100.0 * r.runs 
 / NULLIF(SUM(r.runs) OVER (), 0), 
 1 
 ) AS pct_of_team_batter_runs 
FROM rcb_batter_runs r 
JOIN Player p 
 ON p.Player_Id = r.Player_Id 
ORDER BY r.runs DESC 
LIMIT 6; 
-- RCB wicket-takers 
 

SELECT 

    p.Player_Name, 

    COUNT(*) AS wickets 

FROM v_bowler_wickets w 

JOIN Player p 

    ON p.Player_Id = w.Bowler 

JOIN Matches m 

    ON m.Match_Id = w.Match_Id 

JOIN Season s 

    ON s.Season_Id = m.Season_Id 

WHERE w.Team_Bowling = 2 

  AND s.Season_Year BETWEEN 2013 AND 2016 

GROUP BY p.Player_Id, p.Player_Name 

ORDER BY wickets DESC 

LIMIT 6; 


-- S7.
-- What do you think could be the factors contributing to the high-scoring
-- matches and the impact on viewership and team strategies
-- Match total (both innings incl. extras). "High-scoring" = total >= 350. 
WITH extras AS ( 

    SELECT 

        Match_Id, 

        Over_Id, 

        Ball_Id, 

        Innings_No, 

        SUM(Extra_Runs) AS extra_runs 

    FROM Extra_Runs 

    GROUP BY Match_Id, Over_Id, Ball_Id, Innings_No 

), 

match_totals AS ( 

    SELECT 

        b.Match_Id, 

        SUM( 

            COALESCE(b.Runs_Scored, 0) 

            + COALESCE(e.extra_runs, 0) 

        ) AS total_runs 

    FROM Ball_by_Ball b 

    JOIN Matches m 

        ON m.Match_Id = b.Match_Id 

    JOIN Season s 

        ON s.Season_Id = m.Season_Id 

    LEFT JOIN extras e 

        ON e.Match_Id = b.Match_Id 

       AND e.Over_Id = b.Over_Id 

       AND e.Ball_Id = b.Ball_Id 

       AND e.Innings_No = b.Innings_No 

    WHERE b.Innings_No IN (1, 2) 

      AND s.Season_Year BETWEEN 2013 AND 2016 

    GROUP BY b.Match_Id 

) 

SELECT 

    v.Venue_Name, 

    COUNT(*) AS matches, 

    ROUND(AVG(mt.total_runs), 1) AS avg_match_total, 

    SUM(CASE WHEN mt.total_runs >= 350 THEN 1 ELSE 0 END) 

        AS high_scoring_matches, 

    ROUND( 

        100.0 * SUM(CASE WHEN mt.total_runs >= 350 THEN 1 ELSE 0 END) 

        / COUNT(*), 

        1 

    ) AS pct_high_scoring 

FROM match_totals mt 

JOIN Matches m 

    ON m.Match_Id = mt.Match_Id 

JOIN Venue v 

    ON v.Venue_Id = m.Venue_Id 

GROUP BY v.Venue_Id, v.Venue_Name 

HAVING COUNT(*) >= 8 

ORDER BY avg_match_total DESC; 

-- Measure the percentage of runs coming from boundaries 
-- Boundary share of runs by season (a driver of high scores) 
 

SELECT 

    s.Season_Year, 

    SUM(COALESCE(b.Runs_Scored, 0)) AS batter_runs, 

    SUM( 

        CASE 

            WHEN b.Runs_Scored IN (4, 6) 

            THEN b.Runs_Scored 

            ELSE 0 

        END 

    ) AS boundary_runs, 

    ROUND( 

        100.0 * SUM( 

            CASE 

                WHEN b.Runs_Scored IN (4, 6) 

                THEN b.Runs_Scored 

                ELSE 0 

            END 

        ) / NULLIF(SUM(COALESCE(b.Runs_Scored, 0)), 0), 

        1 

    ) AS pct_runs_from_boundaries 

FROM Ball_by_Ball b 

JOIN Matches m 

    ON m.Match_Id = b.Match_Id 

JOIN Season s 

    ON s.Season_Id = m.Season_Id 

WHERE s.Season_Year BETWEEN 2013 AND 2016 

GROUP BY s.Season_Year 

ORDER BY s.Season_Year; 


-- S8.
-- Analyze the impact of home-ground advantage on team performance and
-- identify strategies to maximize this advantage for RCB.

-- Home = M Chinnaswamy Stadium (Venue_Id 1)

SELECT
    CASE
        WHEN Venue_Id = 1 THEN 'Home (Chinnaswamy)'
        ELSE 'Away / neutral'
    END AS location,
    COUNT(*) AS played,
    SUM(Match_Winner = 2) AS wins,
    ROUND(
        100.0 * SUM(Match_Winner = 2) / COUNT(*),
        1
    ) AS win_pct
FROM Matches
WHERE (Team_1 = 2 OR Team_2 = 2)
  AND Match_Winner IS NOT NULL
GROUP BY location;
-- Check whether home advantage is consistent each season-- 
SELECT
    s.Season_Year,
    CASE
        WHEN m.Venue_Id = 1 THEN 'Home'
        ELSE 'Away / neutral'
    END AS location,
    COUNT(*) AS played,
    SUM(m.Match_Winner = 2) AS wins,
    ROUND(
        100.0 * SUM(m.Match_Winner = 2) / COUNT(*),
        1
    ) AS win_pct
FROM Matches m
JOIN Season s
    ON s.Season_Id = m.Season_Id
WHERE (m.Team_1 = 2 OR m.Team_2 = 2)
  AND m.Match_Winner IS NOT NULL
GROUP BY s.Season_Year, location
ORDER BY s.Season_Year, location;
SELECT
    s.Season_Year,
    CASE
        WHEN m.Venue_Id = 1 THEN 'Home'
        ELSE 'Away / neutral'
    END AS location,
    COUNT(*) AS played,
    SUM(m.Match_Winner = 2) AS wins,
    ROUND(
        100.0 * SUM(m.Match_Winner = 2) / COUNT(*),
        1
    ) AS win_pct
FROM Matches m
JOIN Season s
    ON s.Season_Id = m.Season_Id
WHERE (m.Team_1 = 2 OR m.Team_2 = 2)
  AND m.Match_Winner IS NOT NULL
GROUP BY s.Season_Year, location
ORDER BY s.Season_Year, location;
SELECT
    CASE
        WHEN
            (Toss_Winner = 2 AND Toss_Decide = 1)
            OR
            (Toss_Winner <> 2 AND Toss_Decide = 2)
        THEN 'Bat first'
        ELSE 'Chase'
    END AS rcb_innings,
    COUNT(*) AS played,
    SUM(Match_Winner = 2) AS wins,
    ROUND(
        100.0 * SUM(Match_Winner = 2) / COUNT(*),
        1
    ) AS win_pct
FROM Matches
WHERE (Team_1 = 2 OR Team_2 = 2)
  AND Venue_Id = 1
  AND Match_Winner IS NOT NULL
GROUP BY rcb_innings;

-- S9.
-- Come up with a visual and analytical analysis of the RCB's past season's
-- performance and potential reasons for them not winning a trophy.

-- Season scoreboard: results, runs, wickets (reuses the O11 idea) 
SELECT 

    s.Season_Year, 

    COUNT(*) AS matches_played, 

  

    SUM(CASE 

        WHEN m.Match_Winner = 2 THEN 1 ELSE 0 

    END) AS wins, 

  

    SUM(CASE 

        WHEN m.Match_Winner IS NOT NULL 

         AND m.Match_Winner <> 2 THEN 1 ELSE 0 

    END) AS losses, 

  

    SUM(CASE 

        WHEN m.Match_Winner IS NULL THEN 1 ELSE 0 

    END) AS no_results, 

  

    ROUND( 

        100.0 * SUM(CASE 

            WHEN m.Match_Winner = 2 THEN 1 ELSE 0 

        END) 

        / NULLIF(SUM(CASE 

            WHEN m.Match_Winner IS NOT NULL THEN 1 ELSE 0 

        END), 0), 

        1 

    ) AS win_pct_of_decided_matches 

  

FROM Matches m 

JOIN Season s 

    ON s.Season_Id = m.Season_Id 

WHERE (m.Team_1 = 2 OR m.Team_2 = 2) 

  AND s.Season_Year BETWEEN 2013 AND 2016 

GROUP BY s.Season_Year 

ORDER BY s.Season_Year; 
 
-- RCB's last match of each season (the 2016 final) - result and margin 

-- Query 2Find RCB's final match in each season 
WITH rcb_matches AS ( 

    SELECT 

        m.Match_Id, 

        m.Match_Date, 

        m.Season_Id, 

        m.Team_1, 

        m.Team_2, 

        m.Match_Winner, 

        m.Win_Margin, 

        ROW_NUMBER() OVER ( 

            PARTITION BY m.Season_Id 

            ORDER BY m.Match_Date DESC, m.Match_Id DESC 

        ) AS rn 

    FROM Matches m 

    JOIN Season s 

        ON s.Season_Id = m.Season_Id 

    WHERE (m.Team_1 = 2 OR m.Team_2 = 2) 

      AND s.Season_Year BETWEEN 2013 AND 2016 

      AND m.Match_Winner IS NOT NULL 

) 

SELECT 

    s.Season_Year, 

    r.Match_Date, 

    t1.Team_Name AS team_1, 

    t2.Team_Name AS team_2, 

    w.Team_Name AS winner, 

    r.Win_Margin 

FROM rcb_matches r 

JOIN Season s 

    ON s.Season_Id = r.Season_Id 

JOIN Team t1 

    ON t1.Team_Id = r.Team_1 

JOIN Team t2 

    ON t2.Team_Id = r.Team_2 

LEFT JOIN Team w 

    ON w.Team_Id = r.Match_Winner 

WHERE r.rn = 1 

ORDER BY s.Season_Year; 
-- Query 3 — Kohli's runs by season 
-- Kohli's runs per season (the team's fortunes track him) 
 

SELECT 

    s.Season_Year, 

    SUM(COALESCE(b.Runs_Scored, 0)) AS kohli_runs 

FROM Ball_by_Ball b 

JOIN Matches m 

    ON m.Match_Id = b.Match_Id 

JOIN Season s 

    ON s.Season_Id = m.Season_Id 

JOIN Player p 

    ON p.Player_Id = b.Striker 

WHERE p.Player_Name = 'V Kohli' 

  AND s.Season_Year BETWEEN 2013 AND 2016 

GROUP BY s.Season_Year 

ORDER BY s.Season_Year; 

-- S10.
-- How would you approach this problem, if the objective and subjective
-- questions weren't given?



-- S11.
-- In the "Match" table, some entries in the "Opponent_Team" column are
-- incorrectly spelled as "Delhi_Capitals" instead of "Delhi_Daredevils".
-- Write an SQL query to replace all occurrences of "Delhi_Capitals" with
-- "Delhi_Daredevils".

-- Q11: Correct Delhi_Capitals to Delhi_Daredevils

-- Step 1: Create the demonstration table
DROP TABLE IF EXISTS match_opponent_demo;

CREATE TABLE match_opponent_demo AS
SELECT
    Match_Id,
    CASE
        WHEN Match_Id % 2 = 0 THEN 'Delhi_Capitals'
        ELSE 'Delhi_Daredevils'
    END AS Opponent_Team
FROM Matches
WHERE Team_1 = 6 OR Team_2 = 6;


-- Step 2: Check values BEFORE updating
SELECT
    Opponent_Team,
    COUNT(*) AS total
FROM match_opponent_demo
GROUP BY Opponent_Team;


-- Step 3: Temporarily disable Safe Update Mode
SET SQL_SAFE_UPDATES = 0;


-- Step 4: Correct the spelling
UPDATE match_opponent_demo
SET Opponent_Team = 'Delhi_Daredevils'
WHERE Opponent_Team = 'Delhi_Capitals';


-- Step 5: Check values AFTER updating
SELECT
    Opponent_Team,
    COUNT(*) AS total
FROM match_opponent_demo
GROUP BY Opponent_Team;


-- Step 6: Confirm no incorrect values remain
SELECT COUNT(*) AS remaining_incorrect_rows
FROM match_opponent_demo
WHERE Opponent_Team = 'Delhi_Capitals';


-- Step 7: Re-enable Safe Update Mode
SET SQL_SAFE_UPDATES = 1;

/* ===================================== END OF FILE ===================================== */
