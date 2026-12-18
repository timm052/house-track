-- 0024: details that matter for units and apartments: which floor it's on, whether the building has a lift, and the
-- balcony or courtyard. All optional; a house leaves them empty.
ALTER TABLE property
  ADD COLUMN floor_level smallint CHECK (floor_level BETWEEN -5 AND 150),   -- 0 is the ground floor
  ADD COLUMN has_lift    boolean,
  ADD COLUMN balcony_m2  integer  CHECK (balcony_m2 > 0);
