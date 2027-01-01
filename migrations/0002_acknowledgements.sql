-- The response snapshot and the edit are written by the same SQL statement.
CREATE TABLE operations (
 profile_id TEXT NOT NULL REFERENCES profiles(id), key TEXT NOT NULL, fingerprint TEXT NOT NULL,
 inspection_id TEXT NOT NULL REFERENCES inspections(id),revision INTEGER NOT NULL,
 snapshot TEXT NOT NULL CHECK(json_valid(snapshot)), modified INTEGER NOT NULL,
 PRIMARY KEY(profile_id,key),UNIQUE(inspection_id,revision)
) STRICT;
CREATE INDEX inspection_ledger ON operations(inspection_id,revision);

CREATE TRIGGER snapshot_change AFTER UPDATE OF revision ON inspections
WHEN NEW.revision=OLD.revision+1
BEGIN
 INSERT INTO operations(profile_id,key,fingerprint,inspection_id,revision,snapshot,modified)
 VALUES(NEW.author,NEW.operation,NEW.fingerprint,NEW.id,NEW.revision,
   json_object('id',NEW.id,'title',NEW.title,'asset',NEW.asset,'location',NEW.location,
    'instruction',NEW.instruction,'unit',NEW.unit,'targetLow',NEW.target_low,'targetHigh',NEW.target_high,
    'revision',NEW.revision,'result',NEW.result,'reading',NEW.reading,'note',NEW.note,'digest',NEW.digest,
    'modified',NEW.modified,'author',(SELECT name FROM profiles WHERE id=NEW.author)),NEW.modified);
END;
