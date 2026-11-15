-- Extensions required by the schema.
-- citext: case-insensitive text type for profiles.username.
-- pg_trgm: trigram operators used by the GIN index on events.name (F2 search).
create extension if not exists citext;
create extension if not exists pg_trgm;
