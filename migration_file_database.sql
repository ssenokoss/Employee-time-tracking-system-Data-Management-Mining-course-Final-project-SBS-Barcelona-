DROP TABLE IF EXISTS work_registry CASCADE;
DROP TABLE IF EXISTS work_hours CASCADE;
DROP TABLE IF EXISTS employee CASCADE;
DROP TABLE IF EXISTS location CASCADE;
DROP TABLE IF EXISTS user_roles CASCADE;
DROP TABLE IF EXISTS time_edit_request CASCADE;
DROP TABLE IF EXISTS team CASCADE;

CREATE TABLE user_roles(
  user_role_id SMALLSERIAL PRIMARY KEY,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  role_name TEXT NOT NULL,
  CONSTRAINT user_role_name_unique UNIQUE (role_name)
);

INSERT INTO user_roles(role_name) VALUES
 ('employee'),
 ('manager'),
 ('admin');

CREATE TABLE team (
  team_id    SMALLSERIAL PRIMARY KEY,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  team_name  TEXT NOT NULL,
  manager_id BIGINT,
  CONSTRAINT team_name_key UNIQUE (team_name)
);

CREATE TABLE employee (
  employee_id SMALLSERIAL PRIMARY KEY,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  first_name TEXT NOT NULL,
  last_name TEXT NOT NULL,
  phone_number TEXT NOT NULL,
  email TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'employee',
  team_id SMALLINT NOT NULL,
  employee_auth_id UUID NOT NULL,
  CONSTRAINT employee_phone_number_key UNIQUE (phone_number),
  CONSTRAINT employee_email_key UNIQUE (email),
  CONSTRAINT employee_auth_id_key UNIQUE (employee_auth_id),
  CONSTRAINT employee_role_fkey FOREIGN KEY (role) REFERENCES user_roles (role_name),
  CONSTRAINT employee_auth_fkey FOREIGN KEY (employee_auth_id) REFERENCES auth.users (id),
  CONSTRAINT employee_team_fkey FOREIGN KEY (team_id) REFERENCES team (team_id)
);

ALTER TABLE team
  ADD CONSTRAINT team_manager_fkey
  FOREIGN KEY (manager_id) REFERENCES employee (employee_id);


CREATE TABLE location(
 location_id SMALLSERIAL PRIMARY key,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 location_name TEXT NOT NULL,
 CONSTRAINT location_name_unique UNIQUE(location_name)
);

INSERT INTO location(location_name) VALUES
 ('on-cite'),
 ('office'),
 ('home');
 

CREATE TABLE work_registry(
 work_registry_id BIGSERIAL PRIMARY KEY,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 location_id SMALLINT NOT NULL,
 clock_in TIMESTAMPTZ NOT NULL DEFAULT now(),
 clock_out TIMESTAMPTZ,
 employee_id SMALLINT NOT NULL,
 CONSTRAINT work_registry_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES employee(employee_id),
 CONSTRAINT work_registry_location_id_fkey FOREIGN KEY (location_id) REFERENCES location(location_id),
 work_hours INTERVAL GENERATED ALWAYS AS (clock_out - clock_in) STORED,
 check (clock_out is null or clock_out > clock_in)
 );

CREATE TABLE time_edit_request(
 time_edit_request_id BIGSERIAL PRIMARY KEY,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 work_registry_id BIGINT NOT NULL,
 employee_id SMALLINT NOT NULL,
 requested_clock_in TIMESTAMPTZ,
 requested_clock_out TIMESTAMPTZ,
 reason TEXT NOT NULL,
 status TEXT NOT NULL DEFAULT 'pending',
 reviewed_by SMALLINT,
 reviewed_at TIMESTAMPTZ,
 CONSTRAINT time_edit_request_work_registry_id_fkey FOREIGN KEY (work_registry_id) REFERENCES work_registry(work_registry_id),
 CONSTRAINT time_edit_request_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES employee(employee_id),
 CONSTRAINT time_edit_request_reviewed_by_fkey FOREIGN KEY (reviewed_by) REFERENCES employee(employee_id),
 CHECK (status IN ('pending', 'approved', 'rejected')),
 CHECK (requested_clock_out > requested_clock_in)
);

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT *
    FROM employee
    WHERE employee_auth_id = auth.uid()
      AND role = 'admin'
  )
$$;

CREATE OR REPLACE FUNCTION public.my_team_member_ids()
RETURNS SETOF BIGINT
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT e.employee_id::BIGINT
    FROM public.employee e
    JOIN public.team t
        ON t.team_id = e.team_id
    JOIN public.employee m
        ON m.employee_id = t.manager_id
    WHERE m.employee_auth_id = auth.uid()
      AND m.role = 'manager'
      AND e.employee_id <> m.employee_id;
$$;

GRANT EXECUTE ON FUNCTION public.my_team_member_ids()
TO authenticated;

ALTER TABLE work_registry ENABLE ROW LEVEL SECURITY;
ALTER TABLE employee ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE location ENABLE ROW LEVEL SECURITY;
ALTER TABLE time_edit_request ENABLE ROW LEVEL SECURITY;
ALTER TABLE team ENABLE ROW LEVEL SECURITY;

CREATE POLICY "everyone can read teams"
ON team
FOR SELECT
TO authenticated
USING (
  true
);


CREATE POLICY "see your own employee row"
ON employee
FOR SELECT
TO authenticated
USING (
  employee_auth_id = auth.uid()
);



CREATE POLICY "everyone can read user_roles"
ON user_roles
FOR SELECT
TO authenticated
USING (
  true
);

CREATE POLICY "everyone can read locations"
ON location
FOR SELECT
TO authenticated
USING (
  true
);


CREATE POLICY "employees see their own entries"
ON work_registry
FOR SELECT
TO authenticated
USING (
  employee_id IN (
    SELECT employee_id
    FROM employee
    WHERE employee_auth_id = auth.uid()
  )
);

CREATE POLICY "employees clock in for themselves"
ON work_registry
FOR INSERT
TO authenticated
WITH CHECK (
  employee_id IN (
    SELECT employee_id
    FROM employee
    WHERE employee_auth_id = auth.uid()
  )
);

CREATE POLICY "employees clock out of their open entry"
ON work_registry
FOR UPDATE
TO authenticated
USING (
  clock_out IS NULL
  AND employee_id IN (
    SELECT employee_id
    FROM employee
    WHERE employee_auth_id = auth.uid()
  )
)
WITH CHECK (
  employee_id IN (
    SELECT employee_id
    FROM employee
    WHERE employee_auth_id = auth.uid()
  )
);


CREATE POLICY "employees see their own requests"
ON time_edit_request
FOR SELECT
TO authenticated
USING (
  employee_id IN (
    SELECT employee_id
    FROM employee
    WHERE employee_auth_id = auth.uid()
  )
);

CREATE POLICY "employees create pending requests for themselves"
ON time_edit_request
FOR INSERT
TO authenticated
WITH CHECK (
  status = 'pending'
  AND employee_id IN (
    SELECT employee_id
    FROM employee
    WHERE employee_auth_id = auth.uid()
  )
);

-- ADMIN POLICIES

CREATE POLICY "admins can edit teams"
ON team
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT *
    FROM employee
    WHERE employee_auth_id = auth.uid()
      AND role = 'admin'
  )
);

CREATE POLICY "admins can edit time_edit_request"
ON time_edit_request
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT *
    FROM employee
    WHERE employee_auth_id = auth.uid()
      AND role = 'admin'
  )
);

CREATE POLICY "admins can edit locations"
ON location
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT *
    FROM employee
    WHERE employee_auth_id = auth.uid()
      AND role = 'admin'
  )
);

CREATE POLICY "admins can edit user_roles"
ON user_roles
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT *
    FROM employee
    WHERE employee_auth_id = auth.uid()
      AND role = 'admin'
  )
);

CREATE POLICY "admins can edit work_registry"
ON work_registry
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT *
    FROM employee
    WHERE employee_auth_id = auth.uid()
      AND role = 'admin'
  )
);

CREATE POLICY "admins can edit employees"
ON employee
FOR ALL
TO authenticated
USING (
  is_admin()
);

-- MANAGER POLICIES

CREATE POLICY "managers see their team"
ON employee
FOR SELECT
TO authenticated
USING (
    employee_id IN (
        SELECT public.my_team_member_ids()
    )
);

CREATE POLICY "managers can view team work records"
ON work_registry
FOR SELECT
TO authenticated
USING (
    employee_id IN (
        SELECT public.my_team_member_ids()
    )
);

CREATE POLICY "managers can update team work records"
ON work_registry
FOR UPDATE
TO authenticated
USING (
    employee_id IN (
        SELECT public.my_team_member_ids()
    )
)
WITH CHECK (
    employee_id IN (
        SELECT public.my_team_member_ids()
    )
);

CREATE POLICY "managers can view team edit requests"
ON time_edit_request
FOR SELECT
TO authenticated
USING (
    employee_id IN (
        SELECT public.my_team_member_ids()
    )
);

CREATE POLICY "managers can review team edit requests"
ON time_edit_request
FOR UPDATE
TO authenticated
USING (
    employee_id IN (
        SELECT public.my_team_member_ids()
    )
)
WITH CHECK (
    employee_id IN (
        SELECT public.my_team_member_ids()
    )
);

GRANT SELECT, INSERT, UPDATE, DELETE
ON ALL TABLES IN SCHEMA public
TO authenticated;

GRANT USAGE, SELECT
ON ALL SEQUENCES IN SCHEMA public
TO authenticated;

-- USER SEEDING

INSERT INTO team
  (team_name)
VALUES
  ('Admin'),
  ('Sales'),
  ('HR');

INSERT INTO employee
  (first_name, last_name, phone_number, email, role, team_id, employee_auth_id)
VALUES
  ('Arseniy', 'Potapov', '+1', 'admin@me.com', 'admin',
   (SELECT team_id FROM team WHERE team_name = 'Admin'),
   '506027f5-9e2b-4150-b6fe-2ce777025ac7');

INSERT INTO employee
  (first_name, last_name, phone_number, email, role, team_id, employee_auth_id)
VALUES
  ('Ilya', 'Potapov', '+2', 'employee@me.com', 'employee',(SELECT team_id FROM team WHERE team_name = 'Sales'),
   '4bed470b-4e02-4fcc-9171-247cb1887f14');

   
INSERT INTO employee
  (first_name, last_name, phone_number, email, role, team_id, employee_auth_id)
VALUES
  ('Grigoriy', 'Potapov', '+3', 'manager@me.com','manager', (SELECT team_id FROM team WHERE team_name = 'Sales'),'79efda10-a60d-45ee-8662-66f41c1ee488');


INSERT INTO employee
  (first_name, last_name, phone_number, email, role, team_id, employee_auth_id)
VALUES
  ('Natalia', 'Potapova', '+4', 'employee2@me.com', 'employee',(SELECT team_id FROM team WHERE team_name = 'HR'),
   '9af861b0-d5bf-49cc-9b1d-87d7707ec7fc');


INSERT INTO employee
  (first_name, last_name, phone_number, email, role, team_id, employee_auth_id)
VALUES
  ('Irina', 'Potapova', '+5', 'manager2@me.com', 'manager', (SELECT team_id FROM team WHERE team_name = 'HR'),'632a3629-fc3c-4974-b7fe-7c107841a67a');


UPDATE public.team AS t
SET manager_id = e.employee_id
FROM public.employee AS e
WHERE t.team_id = e.team_id
  AND e.role = 'manager'
  AND t.manager_id IS NULL;



-- ADDED FEATURE 1: Employee cannot choose their time manually, they can only choose now as their clock in and clock out timestamp
ALTER TABLE public.work_registry
ADD CONSTRAINT clock_in_must_be_now
CHECK (clock_in <= now()),
ADD CONSTRAINT clock_out_must_be_now
CHECK (clock_out <= now());

-- ADDED FEATURE 2: If the user forgets to clock out for more than 12 hours, it automatically puts clock-out time and creates a time edit request
CREATE EXTENSION IF NOT EXISTS pg_cron;

CREATE OR REPLACE FUNCTION public.auto_close_forgotten_shifts()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    WITH closed AS (
        UPDATE public.work_registry
        SET clock_out = clock_in + INTERVAL '12 hours'
        WHERE clock_out IS NULL
          AND clock_in < now() - INTERVAL '12 hours'
        RETURNING
            work_registry_id,
            employee_id,
            clock_in,
            clock_out
    )
    INSERT INTO public.time_edit_request (
        work_registry_id,
        employee_id,
        requested_clock_in,
        requested_clock_out,
        reason
    )
    SELECT
        work_registry_id,
        employee_id,
        clock_in,
        clock_out,
        'Automatically clocked out 1 minute after clock-in.'
    FROM closed;
END;
$$;

SELECT cron.schedule(
    'auto-close-forgotten-shifts',
    '*/1 * * * *',
    $$SELECT public.auto_close_forgotten_shifts();$$
);