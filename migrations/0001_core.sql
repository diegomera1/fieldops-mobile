CREATE TABLE profiles(
 id TEXT PRIMARY KEY, name TEXT NOT NULL, team TEXT NOT NULL, title TEXT NOT NULL
) STRICT;

CREATE TABLE tickets(
 hashed TEXT PRIMARY KEY, profile_id TEXT NOT NULL REFERENCES profiles(id), expires INTEGER NOT NULL
) STRICT;

CREATE TABLE sessions(
 hashed TEXT PRIMARY KEY, profile_id TEXT NOT NULL REFERENCES profiles(id), expires INTEGER NOT NULL
) STRICT;
CREATE INDEX live_sessions ON sessions(expires);

CREATE TABLE inspections(
 id TEXT PRIMARY KEY, team TEXT NOT NULL, priority INTEGER NOT NULL,
 title TEXT NOT NULL, asset TEXT NOT NULL, location TEXT NOT NULL, instruction TEXT NOT NULL, unit TEXT NOT NULL,
 target_low INTEGER NOT NULL,target_high INTEGER NOT NULL CHECK(target_high>target_low),
 revision INTEGER NOT NULL DEFAULT 1,
 result TEXT NOT NULL DEFAULT 'scheduled' CHECK(result IN ('scheduled','checked','attention')),
 reading INTEGER CHECK(reading IS NULL OR reading BETWEEN 0 AND 999),note TEXT NOT NULL DEFAULT '',
 digest TEXT CHECK(digest IS NULL OR length(digest)=64),
 modified INTEGER NOT NULL,
 author TEXT REFERENCES profiles(id),
 operation TEXT, fingerprint TEXT,
 CHECK(result='scheduled' OR (reading IS NOT NULL AND length(trim(note))>=3 AND operation IS NOT NULL AND author IS NOT NULL))
) STRICT;
CREATE INDEX team_route ON inspections(team, priority, id);
