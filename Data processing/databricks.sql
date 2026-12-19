-- STEP 1 - Cleaning user profiles (replace 'None' and blanks with 'Not Provided') and numbering each user's profile rows
WITH profile_cleaning AS (
    SELECT
        UP.*,
        ROW_NUMBER() OVER (PARTITION BY UserID ORDER BY UserID) AS profile_row,
        COALESCE(NULLIF(TRIM(REPLACE(Gender, 'None', 'Not Provided')), ''), 'Not Provided') AS Clean_Gender,
        COALESCE(NULLIF(TRIM(REPLACE(`Social Media Handle`, 'None', 'Not Provided')), ''), 'Not Provided') AS Clean_Social_Media_Handle,
        COALESCE(NULLIF(TRIM(REPLACE(Province, 'None', 'Not Provided')), ''), 'Not Provided') AS Clean_Province,
        COALESCE(NULLIF(TRIM(REPLACE(Name, 'None', 'Not Provided')), ''), 'Not Provided') AS Clean_Name,
        COALESCE(NULLIF(TRIM(REPLACE(Surname, 'None', 'Not Provided')), ''), 'Not Provided') AS Clean_Surname
    FROM brighttv.default.user_profiles UP
),

-- STEP 2 - Removing duplicate profiles (keep only one profile row per user)
cleaned_profiles AS (
    SELECT *
    FROM profile_cleaning
    WHERE profile_row = 1
),

-- STEP 3 - Selecting the profile fields, filling in Race and classifying age into age groups
user_profiles_classified AS (
    SELECT
        UserID,
        Age,
        Clean_Gender,
        Clean_Province,
        Clean_Social_Media_Handle,
        Clean_Name,
        Clean_Surname,

        /* Replace this with your actual Race column if it exists */
        COALESCE(Race,'Not Provided') AS Race,

        CASE
            WHEN Age IS NULL OR Age = 0 THEN 'Not Provided'
            WHEN Age BETWEEN 1 AND 8 THEN 'Toddler'
            WHEN Age BETWEEN 9 AND 12 THEN 'Pre-teen'
            WHEN Age BETWEEN 13 AND 17 THEN 'Teenager'
            WHEN Age BETWEEN 18 AND 25 THEN 'Young Adult'
            WHEN Age BETWEEN 26 AND 39 THEN 'Adult'
            WHEN Age BETWEEN 40 AND 59 THEN 'Middle-aged Adult'
            WHEN Age >= 60 THEN 'Senior Citizen'
            ELSE 'Unknown'
        END AS Age_group
    FROM cleaned_profiles
),

-- STEP 4 - Reconciling the user IDs in the viewership table into one UserID
viewership_users AS (
    SELECT
        V.*,
        COALESCE(UserID0, UserID4) AS Reconciled_UserID
    FROM brighttv.default.viewership2 V
),

-- STEP 5 - Joining the viewership records with the cleaned user profiles
joined_viewership AS (
    SELECT
        V.UserID0,
        V.UserID4,
        V.Reconciled_UserID AS UserID,
        V.Channel2 AS Channel,
        V.RecordDate2 AS RecordDate_UTC,
        V.`Duration 2` AS Raw_Duration,

        P.Clean_Gender AS Gender,
        P.Age,
        P.Race,
        P.Clean_Province AS Province,
        P.Clean_Social_Media_Handle AS Social_Media_Handle,
        P.Clean_Name AS Name,
        P.Clean_Surname AS Surname,
        P.Age_group

    FROM viewership_users V
    LEFT JOIN user_profiles_classified P
        ON V.Reconciled_UserID = P.UserID
),

-- STEP 6 - Converting the viewing time from UTC to South African time (SAST)
localized_viewership AS (
    SELECT
        *,
        FROM_UTC_TIMESTAMP(RecordDate_UTC,'Africa/Johannesburg') AS RecordDate_SAST
    FROM joined_viewership
),

-- STEP 7 - Calculating the number of active days for each user
user_active_days AS (
    SELECT
        UserID,
        COUNT(DISTINCT DATE(RecordDate_SAST)) AS active_days_per_user
    FROM localized_viewership
    GROUP BY UserID
),

-- STEP 8 - Calculating each session's duration in seconds and adding the active days to each session
session_metrics AS (
    SELECT
        L.*,
        HOUR(L.Raw_Duration) * 3600 +
        MINUTE(L.Raw_Duration) * 60 +
        SECOND(L.Raw_Duration) AS session_duration_seconds,
        A.active_days_per_user
    FROM localized_viewership L
    LEFT JOIN user_active_days A
        ON L.UserID <=> A.UserID
),

-- STEP 9 - Building the final session-level columns: date and time parts, weekday/weekend,
--          time of day, session duration (seconds, minutes, hours), session type, demographics,
--          monthly sessions and the "count each user once" columns
session_classified AS (

    SELECT

        UserID0,
        UserID4,
        UserID,
        Channel,

        RecordDate_UTC,
        RecordDate_SAST,

        -- STEP 9a - Date and time parts of the viewing session
        DATE(RecordDate_SAST) AS Viewing_date,
        YEAR(RecordDate_SAST) AS Viewing_year,
        MONTHNAME(RecordDate_SAST) AS Viewing_month,
        DATE_FORMAT(RecordDate_SAST,'yyyy-MM') AS Viewing_year_month,
        DAYNAME(RecordDate_SAST) AS Viewing_day,
        HOUR(RecordDate_SAST) AS Viewing_hour,
        DATE_FORMAT(RecordDate_SAST,'HH:mm:ss') AS Viewing_time,

        -- STEP 9b - Classifying the day as Weekend or Weekday
        CASE
            WHEN DAYOFWEEK(RecordDate_SAST) IN (1,7)
                THEN 'Weekend'
            ELSE 'Weekday'
        END AS Day_classification,

        -- STEP 9c - Classifying the time of day
        CASE
            WHEN HOUR(RecordDate_SAST) BETWEEN 0 AND 5 THEN 'Late Night'
            WHEN HOUR(RecordDate_SAST) BETWEEN 6 AND 11 THEN 'Morning'
            WHEN HOUR(RecordDate_SAST) BETWEEN 12 AND 17 THEN 'Afternoon'
            WHEN HOUR(RecordDate_SAST) BETWEEN 18 AND 21 THEN 'Prime Time'
            ELSE 'Late Evening'
        END AS Time_of_day,

        -- STEP 9d - Session duration in seconds, minutes and hours
        session_duration_seconds,
        session_duration_seconds / 60.0 AS session_duration_minutes,
        session_duration_seconds / 3600.0 AS session_duration_hours,

        -- STEP 9e - Classifying the session by how long it lasted
        CASE
            WHEN session_duration_seconds < 300 THEN 'Quick Peek'
            WHEN session_duration_seconds < 1800 THEN 'Short Session'
            WHEN session_duration_seconds < 3600 THEN 'Standard Session'
            WHEN session_duration_seconds < 7200 THEN 'Extended Session'
            ELSE 'Binge Watch'
        END AS session_classification,

        -- STEP 9f - User demographics
        Gender,
        Age,
        Race,
        Age_group,
        Province,
        Social_Media_Handle,
        Name,
        Surname,

        /* ACTIVE DAYS PER USER */

        -- STEP 9g - Active days per user
        active_days_per_user,

        /* MONTHLY SESSIONS PER USER */

        -- STEP 9h - Monthly sessions per user
        COUNT(*)
        OVER (
            PARTITION BY UserID,
            DATE_FORMAT(RecordDate_SAST,'yyyy-MM')
        ) AS monthly_sessions_per_user,

        /* MONTHLY SESSIONS PER USER + CHANNEL */

        -- STEP 9i - Monthly sessions per user and channel
        COUNT(*)
        OVER (
            PARTITION BY UserID,
            Channel,
            DATE_FORMAT(RecordDate_SAST,'yyyy-MM')
        ) AS monthly_sessions_per_user_channel,

        /* 1 ROW PER USER FOR DEMOGRAPHIC COUNTS */

        -- STEP 9j - Flags that give 1 to each user's first session only, so demographics are counted once per user
        CASE
            WHEN ROW_NUMBER()
                 OVER (
                     PARTITION BY UserID
                     ORDER BY RecordDate_SAST
                 ) = 1
            THEN 1
            ELSE 0
        END AS gender_user_count,

        CASE
            WHEN ROW_NUMBER()
                 OVER (
                     PARTITION BY UserID
                     ORDER BY RecordDate_SAST
                 ) = 1
            THEN 1
            ELSE 0
        END AS province_user_count,

        CASE
            WHEN ROW_NUMBER()
                 OVER (
                     PARTITION BY UserID
                     ORDER BY RecordDate_SAST
                 ) = 1
            THEN 1
            ELSE 0
        END AS age_user_count,

        CASE
            WHEN ROW_NUMBER()
                 OVER (
                     PARTITION BY UserID
                     ORDER BY RecordDate_SAST
                 ) = 1
            THEN 1
            ELSE 0
        END AS age_group_user_count,

        CASE
            WHEN ROW_NUMBER()
                 OVER (
                     PARTITION BY UserID
                     ORDER BY RecordDate_SAST
                 ) = 1
            THEN 1
            ELSE 0
        END AS race_user_count

    FROM session_metrics
)

-- STEP 10 - Retrieving the final processed dataset
SELECT *
FROM session_classified;
