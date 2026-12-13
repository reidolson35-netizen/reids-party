CREATE TABLE IF NOT EXISTS guests (
  id      TEXT PRIMARY KEY,            -- what comes after ? in their link
  name    TEXT NOT NULL,
  plus    INTEGER NOT NULL DEFAULT 0,  -- how many people Reid lets them bring
  reply   TEXT NOT NULL DEFAULT '',    -- '', 'yes', 'no'
  bring   INTEGER NOT NULL DEFAULT 0,  -- how many they said they are bringing
  seen    INTEGER NOT NULL DEFAULT 0,
  made    INTEGER NOT NULL,
  replied INTEGER,
  sent    INTEGER NOT NULL DEFAULT 0   -- Reid ticked that he sent them their link
);
CREATE TABLE IF NOT EXISTS tries (k TEXT PRIMARY KEY, n INTEGER NOT NULL, hour INTEGER NOT NULL);
