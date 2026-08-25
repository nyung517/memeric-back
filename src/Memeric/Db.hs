{-# LANGUAGE OverloadedStrings #-}

-- | PostgreSQL access: schema init and the small set of queries the app needs.
module Memeric.Db
  ( withConn
  , initSchema
  , createUser
  , findUserHash
  , getMemo
  , setMemo
  ) where

import Control.Exception (bracket)
import Control.Monad (void)
import Data.Text (Text)
import qualified Data.Text.Encoding as TE
import Database.PostgreSQL.Simple
  ( Connection
  , Only (..)
  , Query
  , close
  , connectPostgreSQL
  , execute
  , execute_
  , query
  , withTransaction
  )

-- | One user owns exactly one memo (a plain string).
schema :: Query
schema =
  "CREATE TABLE IF NOT EXISTS users (\n\
  \  id SERIAL PRIMARY KEY,\n\
  \  user_id TEXT NOT NULL UNIQUE,\n\
  \  password_hash TEXT NOT NULL,\n\
  \  created_at TIMESTAMPTZ NOT NULL DEFAULT now()\n\
  \);\n\
  \CREATE TABLE IF NOT EXISTS memos (\n\
  \  user_id TEXT PRIMARY KEY REFERENCES users (user_id) ON DELETE CASCADE,\n\
  \  content TEXT NOT NULL DEFAULT '',\n\
  \  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()\n\
  \);"

-- | Open a fresh connection for the given DATABASE_URL, run the action, close.
withConn :: Text -> (Connection -> IO a) -> IO a
withConn url = bracket (connectPostgreSQL (TE.encodeUtf8 url)) close

-- | Idempotent schema setup. Run once at startup.
initSchema :: Text -> IO ()
initSchema url = withConn url $ \conn -> void (execute_ conn schema)

-- | Register a user and give them an empty memo (single transaction).
createUser :: Text -> Text -> Text -> IO ()
createUser url uid hash = withConn url $ \conn ->
  withTransaction conn $ do
    void $ execute conn "INSERT INTO users (user_id, password_hash) VALUES (?, ?)" (uid, hash)
    void $ execute conn "INSERT INTO memos (user_id) VALUES (?)" (Only uid)

-- | Look up a user's password hash by userId.
findUserHash :: Text -> Text -> IO (Maybe Text)
findUserHash url uid = withConn url $ \conn -> do
  rows <- query conn "SELECT password_hash FROM users WHERE user_id = ?" (Only uid)
  pure $ case rows of
    [Only h] -> Just h
    _        -> Nothing

-- | Read the user's memo ('' if missing).
getMemo :: Text -> Text -> IO Text
getMemo url uid = withConn url $ \conn -> do
  rows <- query conn "SELECT content FROM memos WHERE user_id = ?" (Only uid)
  pure $ case rows of
    [Only c] -> c
    _        -> ""

-- | Overwrite the user's memo.
setMemo :: Text -> Text -> Text -> IO ()
setMemo url uid content' = withConn url $ \conn ->
  void $ execute conn "UPDATE memos SET content = ?, updated_at = now() WHERE user_id = ?" (content', uid)
