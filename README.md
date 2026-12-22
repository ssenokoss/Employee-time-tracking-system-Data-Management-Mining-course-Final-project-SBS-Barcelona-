# Employee-time-tracking-system-Data-Management-Mining-course-Final-project-SBS-Barcelona-
Employee time-tracking system on Supabase (PostgreSQL). Staff clock in and out with a work location and request corrections, which team managers approve or reject. Row Level Security controls access, and a scheduled job closes forgotten shifts after 12 hours.


# Employee Time Tracking System

In some countries, such as Spain, companies must record when employees start and finish work, to regulate working hours and limit overtime. This app stores and manages those records, with a minimal interface backed by a Supabase (PostgreSQL) database.

## Features

- **Clock in and out:** employees record shifts with a location: on-site, office or home. Hours worked are calculated by the database.
- **Correction requests:** employees can request new times for an existing entry and must give a reason.
- **Manager review:** managers approve or reject their team's requests. Each request has fields for its status, reviewer and review time.
- **Timestamp protection (extra):** clock-in and clock-out default to valid times only; the database rejects future timestamps and any clock-out earlier than its clock-in.
- **Automatic clock-out (extra):** a `pg_cron` job runs every minute, closes shifts open for more than 12 hours, and creates a pending request for the manager to review.

## Roles and access

| Role | Access |
|---|---|
| Employee | Own profile, time entries and requests |
| Manager | Own data, plus their team's profiles, entries and requests |
| Admin | Full access, including employees, teams and roles |

Access is enforced in the database with Row Level Security.

## Database

| Table | Purpose |
|---|---|
| `user_roles` | Available roles: employee, manager, admin |
| `team` | Teams and their managers |
| `employee` | Employee profiles, linked to Supabase Auth users |
| `location` | Work locations |
| `work_registry` | Clock-in and clock-out records |
| `time_edit_request` | Correction requests and review details |

## Setup

1. Create the users in Supabase Authentication.
2. Replace the `employee_auth_id` values in the migration with your users' UUIDs.
3. Run the migration in the Supabase SQL Editor. **It drops and recreates existing tables with the same names.**
