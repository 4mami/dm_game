# Detective Murdering Game: Next.js(Vercel) + Hono(AWS Lambda) 開発環境

フロントエンド(Next.js / TS)は Vercel、バックエンド(Hono / Node.js / TS)は AWS Lambda へのデプロイを前提とした Dev Container 構成。

両者とも Node.js で動くため、開発用コンテナは 1 つにまとめている。DB などを追加する場合は、`docker-compose.yml` に別サービスとして足す。

## 構成

- `docker-compose.yml` — 開発用コンテナ `dev` の 1 サービス。ポート 3000(frontend)と 3001(backend)を公開する。
- `docker/Dockerfile` — Node.js 26 + Vercel CLI + AWS CLI v2 + GitHub CLI。
- `.devcontainer/devcontainer.json` — Dev Container 設定。
- `.claude/` — Claude Code のプロジェクト設定。コードを変更したのにドキュメント(`CLAUDE.md`、`README.md`、`docs/`)を変更していないとき、更新の要否を確認させる Stop フックを置いている(`.claude/hooks/check-docs.sh`)。
- `frontend/`、`backend/` — 各アプリの置き場所(コンテナ内では `/workspace/frontend`、`/workspace/backend`)。
- `cfn/` — CloudFormation テンプレート。Hono が生成する CDK(Lambda 関数とその公開設定)以外の AWS リソースはここで管理する。現在の `template.yml` は課金されないダミーリソースだけを持つ雛形。

## 初回セットアップ

1. `.env.sample` から `.env` を作成し、`USERID`(`id -u`)、`GROUPID`(`id -g`)、`USERNAME` を設定する。
2. ホスト側に `~/.claude.json` が存在することを確認する(コンテナへバインドマウントするため。無いと Docker がディレクトリとして作成してしまう)。
3. VS Code でこのディレクトリを開き、「Dev Containers: Reopen in Container」を実行する。
   - 直接起動する場合: `docker compose up -d --build` → `docker compose exec dev bash`。

## アプリの作成(コンテナ内)

- frontend: `cd frontend && npx create-next-app@latest . --ts`
- backend: `cd backend && npm create hono@latest .` を実行し、テンプレートに `aws-lambda` を選ぶ。

## 無料枠で運用するための前提

- Lambda は API Gateway ではなく Lambda Function URL で公開する(API Gateway の無料枠は最大 12 か月)。
- Lambda を VPC に入れない(NAT Gateway が有料のため)。DB は AWS 外の無料枠サービスを使う。
- Function URL を認証なしで公開する場合は、アプリ側の認証と `reservedConcurrency` による同時実行数の制限を必ず設定する。
- Lambda のランタイムはコンテナと同じ Node.js 26(`nodejs26.x`)に揃える。
- AWS の無料プランは 6 か月でアカウントが閉鎖されるため、期限内に有料プランへ移行し、月の支出上限を設定する。
- Vercel の Hobby プランは個人・非商用利用に限られる。

## 注意事項

- コンテナにはこのディレクトリ(`docker-compose.yml` がある場所)を `/workspace` としてマウントする。コンテナ内で git を使うには、このディレクトリをリポジトリのルートにする(`git init` する)。
- 設計判断と調査記録は `docs/decisions.md`、Claude Code 向けの指示は `CLAUDE.md` を参照。
