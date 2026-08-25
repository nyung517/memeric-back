# memeric-back

여러 유저가 사용할 수 있는 심플한 메모장 서비스의 **백엔드**입니다.
각 유저는 **하나의 메모장(문자열 하나)** 을 가지며, 회원가입/로그인 후 자신의 메모를 읽고 저장할 수 있습니다.

프론트엔드: [nyung517/memeric-front](https://github.com/nyung517/memeric-front)

## 기술 스택

| 부분 | 사용 |
|---|---|
| 언어 | Haskell (GHC 9.10) |
| 웹 프레임워크 | [scotty](https://hackage.haskell.org/package/scotty) + [warp](https://hackage.haskell.org/package/warp) (WAI) |
| DB | PostgreSQL 16 (postgresql-simple) |
| 인증 | JWT (HS256, [jwt](https://hackage.haskell.org/package/jwt)) |
| 비밀번호 | bcrypt ([cryptonite](https://hackage.haskell.org/package/cryptonite) `Crypto.KDF.BCrypt`) |
| 배포 | Dockerfile + docker-compose (podman 호환) |

## 기능

- **회원가입** — `id`/`password` 쌍으로 가입. 비밀번호는 bcrypt로 해싱되어 저장됩니다.
- **로그인** — 성공 시 24시간짜리 JWT를 발급합니다.
- **메모** — JWT로 본인 확인 후 메모(문자열) 조회/저장. 가입하면 빈 메모가 자동 생성됩니다.

## 빠른 시작 (Docker Compose / Podman)

> 프론트 레포(`memeric-front`)가 `memeric-back`과 **같은 부모 디렉터리**에 있어야 합니다
> (compose가 `../memeric-front`를 빌드합니다).

```bash
# 1. 두 레포를 같은 폴더에 클론
git clone https://github.com/nyung517/memeric-back.git
git clone https://github.com/nyung517/memeric-front.git

# 2. 환경 변수 준비
cd memeric-back
cp .env.example .env        # JWT_SECRET은 꼭 변경할 것

# 3a. podman 사용 시 (podman-compose)
podman-compose up -d --build

# 3b. 또는 docker compose
docker compose up -d --build
```

실행 후:

- 프론트엔드: <http://localhost:5173>
- 백엔드: <http://localhost:8080> (`GET /api/health`로 확인)

정지: `podman-compose down` / `docker compose down` (볼륨까지 삭제하려면 `-v`)

> **podman 참고**: 이미지는 `docker.io/` 프리픽스를 명시해 docker.io 레지스트리에서
> 받도록 했습니다. 루트리스 podman도 그대로 동작합니다. `podman compose`(내장
> docker-compose 호환)와 `podman-compose`(Python) 둘 다 지원합니다.

## 로컬 개발 (컨테이너 없이)

```bash
# 백엔드 (GHC 9.10 + cabal 필요)
cd memeric-back
export DATABASE_URL="postgres://memeric:memeric@localhost:5432/memeric"
export JWT_SECRET="some-long-random-secret"
cabal run memeric-back

# 프론트 (Node 20+ 필요) — 별도 터미널에서
cd memeric-front
npm install
npm run dev        # http://localhost:5173, /api는 8080으로 프록시
```

## 환경 변수

| 변수 | 기본값 | 설명 |
|---|---|---|
| `DATABASE_URL` | `postgres://memeric:memeric@localhost:5432/memeric` | PostgreSQL 연결 문자열 |
| `JWT_SECRET` | `dev-secret-change-me` | JWT 서명 키 (반드시 변경!) |
| `PORT` | `8080` | 백엔드 포트 |

docker compose를 쓸 때는 `.env`의 `POSTGRES_USER`/`POSTGRES_PASSWORD`/`POSTGRES_DB`가
db 서비스와 백엔드의 `DATABASE_URL`을 구성합니다.

## API

모든 요청/응답은 JSON입니다. 인증이 필요한 API는 `Authorization: Bearer <token>` 헤더를 사용합니다.

| Method | Path | 인증 | 설명 |
|---|---|---|---|
| `POST` | `/api/auth/signup` | - | `{ "userId": "...", "password": "..." }` → 201 |
| `POST` | `/api/auth/login` | - | 같은 body → `{ "token": "..." }` |
| `GET` | `/api/memo` | ✅ | 내 메모 조회 → `{ "content": "..." }` |
| `PUT` | `/api/memo` | ✅ | `{ "content": "..." }` 저장 (최대 10,000자) |
| `GET` | `/api/health` | - | `{ "status": "ok" }` |

에러 응답 예: `{ "error": "user already exists" }` (409)

- 회원가입 규칙: userId는 2~32자의 영문/숫자/`_`/`-`, 비밀번호는 6자 이상.
- JWT 수명은 24시간이며, 만료·위조 토큰은 401로 거부됩니다.

## DB 스키마

```sql
CREATE TABLE users (
  id            SERIAL PRIMARY KEY,
  user_id       TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE memos (
  user_id    TEXT PRIMARY KEY REFERENCES users (user_id) ON DELETE CASCADE,
  content    TEXT NOT NULL DEFAULT '',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
```

스키마는 백엔드 시작 시 `CREATE TABLE IF NOT EXISTS`로 자동 생성됩니다.

## 프로젝트 구조

```
memeric-back/
├── src/
│   ├── Main.hs           # 진입점: env 로드, 스키마 초기화, 서버 실행
│   └── Memeric/
│       ├── App.hs        # 라우트, JWT 가드, 에러 처리
│       ├── Auth.hs       # bcrypt 해싱, JWT 발급/검증
│       ├── Db.hs         # PostgreSQL 접속/쿼리
│       └── Types.hs      # JSON 요청/응답 타입
├── Dockerfile
├── docker-compose.yml    # db + backend + frontend
├── .env.example
└── memeric-back.cabal
```

## 보안 참고

- 비밀번호는 bcrypt(비용 10)로 해싱되어 저장됩니다.
- JWT는 HS256 + `JWT_SECRET`으로 서명하며, 만료 검증을 수행합니다.
- 프로덕션 배포 시 `JWT_SECRET`을 긴 랜덤 문자열로 설정하고, HTTPS를 사용하세요.
