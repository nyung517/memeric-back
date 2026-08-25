{-# LANGUAGE OverloadedStrings #-}

-- | Entry point: read env, init schema, serve.
module Main (main) where

import Control.Monad (when)
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.Text.IO as TIO
import Network.Wai.Handler.Warp (defaultSettings, runSettings, setPort)
import System.Environment (lookupEnv)
import Text.Read (readMaybe)

import Memeric.App (app)
import Memeric.Db (initSchema)

defaultDbUrl :: Text
defaultDbUrl = "postgres://memeric:memeric@localhost:5432/memeric"

defaultSecret :: Text
defaultSecret = "dev-secret-change-me"

main :: IO ()
main = do
  portNum <- fmap (maybe (8080 :: Int) (fromMaybe 8080 . readMaybe)) (lookupEnv "PORT")
  dbUrlEnv <- lookupEnv "DATABASE_URL"
  secretEnv <- lookupEnv "JWT_SECRET"
  let dbUrl = maybe defaultDbUrl T.pack dbUrlEnv
      jwtSecret = maybe defaultSecret T.pack secretEnv
  when (jwtSecret == defaultSecret) $
    TIO.putStrLn "WARNING: JWT_SECRET is unset, using the default. Set JWT_SECRET in production!"
  initSchema dbUrl
  TIO.putStrLn $ "memeric-back listening on :" <> T.pack (show portNum)
  runSettings (setPort (fromIntegral portNum) defaultSettings) =<< app dbUrl jwtSecret
