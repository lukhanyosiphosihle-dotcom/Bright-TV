# Bright-TV

# BrightTV Viewership Analytics

An end-to-end analysis of BrightTV user profiles and viewing sessions, built to help the Customer Value Management (CVM) team grow the subscriber base.

**Tools:** SQL (Databricks), Excel (pivot tables), PowerPoint, Power BI

## Business questions
1. What are the user and usage trends?
2. What factors influence consumption?
3. What content would lift consumption on low-consumption days?
4. What initiatives would grow the user base?

## Data
| Table | Description |
|---|---|
| `user_profiles` | One row per user: gender, race, age, province, social handle |
| `viewership2` | One row per viewing session: user, channel, start time (UTC), duration |

- Period: 1 Jan to 1 Apr 2016 (April has 5 sessions, so analysis focuses on Jan to Mar)
- 10,000 sessions, 4,386 unique users, 1,523 hours watched
- All timestamps converted from UTC to South African time (`Africa/Johannesburg`)

## Method
1. **Clean profiles:** replace `None` and blanks with `Not Provided`; keep one profile row per user.
2. **Reconcile IDs:** `COALESCE(UserID0, UserID4)` gives one `UserID`.
3. **Join** sessions to profiles and convert time to SAST.
4. **Create features:** viewing date, month, weekday, hour, weekday/weekend, time of day, session length (seconds, minutes, hours) and session type.
5. **Count each user once** with `ROW_NUMBER() OVER (PARTITION BY UserID ...)` flags (`gender_user_count`, `province_user_count`, ...), so demographics are not inflated by multiple sessions.
6. **Add** active days per user and monthly sessions per user and per user and channel.
7. **Analyse** in Excel pivot tables (all duration totals shown in **hours**) and summarise in PowerPoint.

> Tip: sum `session_duration_hours` per session row. Never sum per-user totals repeated on each session row, as that inflates hours.

## Key findings
- **Growth:** March had 2.2x the sessions and 2.9x the hours of January.
- **Retention gap:** 51% of users had a single session; only 25% of January users returned in February.
- **Low days:** Monday averages 8.8 hours per day vs 22.8 on Saturday.
- **Content:** ICC Cricket World Cup 2011 and SuperSport Live Events deliver 48% of all hours.
- **Audience:** 85% of users are male; Gauteng and Western Cape make up 54% of users.
- **Engagement:** 69% of sessions are under 5 minutes; 0.95% of sessions (2h+) deliver 17% of hours.

## Recommendations
- Move or repeat marquee sport and music/entertainment content on Mondays and Tuesdays.
- Add re-engagement campaigns for new users in their first two weeks.
- Promote Africa Magic, Trace TV and Cartoon Network to grow female viewership.
- Run regional campaigns in provinces with small user shares.

## Repository structure
```
├── sql/BrightTV_session_table.sql
├── excel/Bright_TV_processed_dataset_hours.xlsx
├── presentation/BrightTV_Viewership_Insights.pptx
├── powerbi/            # add your .pbix and screenshots here
└── README.md
```

## Data notes
- Channel names have inconsistent capitals (`Supersport Live Events` vs `SuperSport Live Events`, `SawSee` vs `Sawsee`); these were combined for analysis.
- `Break in transmission` appears as a channel (66 sessions) and is not real content.
- Race is missing for 12% of users and gender for 4%.
- The data has no subscription or payment fields, so "user growth" means active viewers, not paying subscribers.

## Author
Lukhanyo Vunjana
