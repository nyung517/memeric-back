{-# LANGUAGE OverloadedStrings #-}

-- | Password hashing (bcrypt) and JWT issue/verify (HS256).
module Memeric.Auth
  ( hashPassword
  , verifyPassword
  , issueToken
  , verifyToken
  ) where

import Control.Monad (guard)
import qualified Crypto.KDF.BCrypt as BCrypt
import Crypto.Random () -- brings the MonadRandom IO instance into scope
import Data.Aeson (Value (String))
import qualified Data.ByteString as BS
import qualified Data.Map.Strict as Map
import Data.Text (Text)
import qualified Data.Text.Encoding as TE
import Data.Time.Clock (NominalDiffTime)
import Data.Time.Clock.POSIX (getPOSIXTime)
import Prelude hiding (exp)
import Web.JWT
  ( ClaimsMap (..)
  , JWTClaimsSet (..)
  , claims
  , decodeAndVerifySignature
  , encodeSigned
  , exp
  , hmacSecret
  , numericDate
  , secondsSinceEpoch
  , stringOrURI
  , stringOrURIToText
  , sub
  , toVerify
  )

-- | JWT lifetime: 24 hours.
tokenTtl :: NominalDiffTime
tokenTtl = 24 * 60 * 60

-- | bcrypt-hash a plain-text password. Cost 10 is a sane default.
hashPassword :: Text -> IO BS.ByteString
hashPassword pw = BCrypt.hashPassword 10 (TE.encodeUtf8 pw)

-- | Constant-time check of a plain password against a stored bcrypt hash.
verifyPassword :: Text -> BS.ByteString -> Bool
verifyPassword pw hash = BCrypt.validatePassword (TE.encodeUtf8 pw) hash

-- | Issue a signed HS256 JWT with @sub@ = userId and a 24h expiry.
issueToken :: Text -> Text -> IO Text
issueToken secret userId = do
  now <- getPOSIXTime
  let claimsSet = mempty
        { sub = stringOrURI userId
        , iat = numericDate now
        , exp = numericDate (now + tokenTtl)
        , unregisteredClaims = ClaimsMap (Map.singleton "role" (String "user"))
        }
  pure (encodeSigned (hmacSecret secret) mempty claimsSet)

-- | Verify a token's signature and expiry; return the userId on success.
verifyToken :: Text -> Text -> IO (Maybe Text)
verifyToken secret token = do
  now <- getPOSIXTime
  pure $ do
    jwt <- decodeAndVerifySignature (toVerify (hmacSecret secret)) token
    let cs = claims jwt
    e <- exp cs
    guard (secondsSinceEpoch e > now)
    s <- sub cs
    pure (stringOrURIToText s)
