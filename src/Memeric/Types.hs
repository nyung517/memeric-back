{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedStrings #-}

-- | JSON request/response types shared across handlers.
module Memeric.Types
  ( Credentials (..)
  , MemoRequest (..)
  , MemoResponse (..)
  , MessageResponse (..)
  , TokenResponse (..)
  , ErrorResponse (..)
  , HealthResponse (..)
  ) where

import Data.Aeson (FromJSON, ToJSON (..), object, (.=))
import Data.Text (Text)
import GHC.Generics (Generic)

-- | POST /api/auth/signup, POST /api/auth/login body
data Credentials = Credentials
  { userId :: !Text
  , password :: !Text
  } deriving (Generic, Show)

instance FromJSON Credentials

-- | PUT /api/memo body
data MemoRequest = MemoRequest
  { content :: !Text
  } deriving (Generic, Show)

instance FromJSON MemoRequest

data MemoResponse = MemoResponse
  { content :: !Text
  } deriving (Generic, Show)

instance ToJSON MemoResponse

data MessageResponse = MessageResponse
  { message :: !Text
  } deriving (Generic, Show)

instance ToJSON MessageResponse

data TokenResponse = TokenResponse
  { token :: !Text
  } deriving (Generic, Show)

instance ToJSON TokenResponse

data ErrorResponse = ErrorResponse
  { errMsg :: !Text
  } deriving (Show)

instance ToJSON ErrorResponse where
  toJSON (ErrorResponse m) = object ["error" .= m]

data HealthResponse = HealthResponse
  { status :: !Text
  } deriving (Generic, Show)

instance ToJSON HealthResponse
