{-# LANGUAGE OverloadedStrings #-}

-- | The WAI application: routes, auth guard, and JSON error handling.
module Memeric.App (app) where

import Control.Exception (try)
import Control.Monad (guard)
import Data.Aeson (FromJSON, eitherDecode)
import Data.Char (isAsciiLower, isAsciiUpper, isDigit)
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import qualified Data.Text.Lazy as TL
import Database.PostgreSQL.Simple (SqlError (..))
import Network.HTTP.Types (status201, status400, status401, status409, status500)
import Network.Wai (Application)
import Network.Wai.Middleware.Cors (simpleCors)
import Web.Scotty
  ( ActionM
  , body
  , get
  , header
  , json
  , liftIO
  , middleware
  , post
  , put
  , scottyApp
  , status
  )

import Memeric.Auth (hashPassword, issueToken, verifyPassword, verifyToken)
import Memeric.Db (createUser, findUserHash, getMemo, setMemo)
import Memeric.Types
  ( Credentials (..)
  , ErrorResponse (ErrorResponse)
  , HealthResponse (HealthResponse)
  , MemoRequest (MemoRequest)
  , MemoResponse (MemoResponse)
  , MessageResponse (MessageResponse)
  , TokenResponse (TokenResponse)
  )

-- | Upper bound for a memo, purely to keep requests sane.
maxMemoLength :: Int
maxMemoLength = 10000

-- | Build the application. Takes the DATABASE_URL and JWT secret.
app :: Text -> Text -> IO Application
app dbUrl jwtSecret = scottyApp $ do
  middleware simpleCors

  get "/api/health" $
    json (HealthResponse "ok")

  post "/api/auth/signup" $ do
    result <- parseBody
    case result of
      Left err -> badRequest (T.pack err)
      Right (Credentials uid pw)
        | not (validUserId uid) ->
            badRequest "userId must be 2-32 chars: letters, digits, '_' or '-'"
        | T.length pw < 6 ->
            badRequest "password must be at least 6 characters"
        | otherwise -> do
            existing <- liftIO $ findUserHash dbUrl uid
            case existing of
              Just _ -> conflict "user already exists"
              Nothing -> do
                hash <- TE.decodeUtf8 <$> liftIO (hashPassword pw)
                outcome <- liftIO $ tryCreateUser dbUrl uid hash
                case outcome of
                  Left SqlError {sqlState = "23505"} -> conflict "user already exists"
                  Left _ -> internalError "failed to create user"
                  Right () -> status status201 >> json (MessageResponse "signed up")

  post "/api/auth/login" $ do
    result <- parseBody
    case result of
      Left err -> badRequest (T.pack err)
      Right (Credentials uid pw) -> do
        mHash <- liftIO $ findUserHash dbUrl uid
        case mHash of
          Nothing -> unauthorized
          Just h
            | verifyPassword pw (TE.encodeUtf8 h) -> do
                t <- liftIO $ issueToken jwtSecret uid
                json (TokenResponse t)
            | otherwise -> unauthorized

  get "/api/memo" $
    requireAuth jwtSecret $ \uid -> do
      c <- liftIO $ getMemo dbUrl uid
      json (MemoResponse c)

  put "/api/memo" $
    requireAuth jwtSecret $ \uid -> do
      result <- parseBody
      case result of
        Left err -> badRequest (T.pack err)
        Right (MemoRequest c)
          | T.length c > maxMemoLength -> badRequest "memo too long (max 10000 chars)"
          | otherwise -> do
              liftIO $ setMemo dbUrl uid c
              json (MemoResponse c)

-- | Wrap a handler with JWT auth; extracts the userId from the Bearer token.
requireAuth :: Text -> (Text -> ActionM ()) -> ActionM ()
requireAuth secret handler = do
  mToken <- bearerToken . fmap TL.toStrict <$> header "Authorization"
  case mToken of
    Nothing -> unauthorized
    Just tok -> do
      mUid <- liftIO $ verifyToken secret tok
      case mUid of
        Nothing -> unauthorized
        Just uid -> handler uid

-- | Parse "Authorization: Bearer <token>".
bearerToken :: Maybe Text -> Maybe Text
bearerToken mHeader = do
  h <- mHeader
  let (scheme, rest) = T.breakOn " " h
  guard (T.toLower scheme == "bearer")
  let t = T.stripStart rest
  guard (not (T.null t))
  pure t

validUserId :: Text -> Bool
validUserId uid =
  let len = T.length uid
   in len >= 2
        && len <= 32
        && T.all
          (\c -> isAsciiLower c || isAsciiUpper c || isDigit c || c == '_' || c == '-')
          uid

parseBody :: FromJSON a => ActionM (Either String a)
parseBody = eitherDecode <$> body

tryCreateUser :: Text -> Text -> Text -> IO (Either SqlError ())
tryCreateUser url uid hash = try (createUser url uid hash)

badRequest :: Text -> ActionM ()
badRequest msg = status status400 >> json (ErrorResponse msg)

unauthorized :: ActionM ()
unauthorized = status status401 >> json (ErrorResponse "unauthorized")

conflict :: Text -> ActionM ()
conflict msg = status status409 >> json (ErrorResponse msg)

internalError :: Text -> ActionM ()
internalError msg = status status500 >> json (ErrorResponse msg)
