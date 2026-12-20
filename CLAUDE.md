# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## 概要

フロントエンド(Next.js / TypeScript)を **Vercel**、バックエンド(Hono / Node.js / TypeScript)を **AWS Lambda** にデプロイする Web アプリ。

作るのは「探偵殺人ゲーム」。ゲームの説明は `docs/about-game.md`、ゲームに直接関係しないアプリの仕様は `docs/about-app.md` に書いてある

**大前提: ずっと無料で運用する。** 構成・サービス選定はすべてこの前提で判断する。採用・不採用の理由と、根拠にした料金・無料枠の調査結果(日付・出典つき)は `docs/decisions.md` を参照。料金体系は変わりやすいため、課金に関わる判断の前には公式ページで再照合すること。

## 現状

- 整備済み: Dev Container(開発用コンテナ 1 つ)。
- 整備済み: ドキュメント更新の確認用 Stop フック(`.claude/settings.json`、`.claude/hooks/check-docs.sh`)。差し戻されたら、更新が要るかを判断し、要らなければそう伝えて終える。
- `cfn/`: CloudFormation テンプレートの置き場所。現状はダミーテンプレートのみ。
- 確認済み(2026-12-20): Docker イメージのビルドと Dev Container の起動。
- 未作成: `frontend/`(Next.js)と `backend/`(Hono)のアプリ本体。中身は `.gitignore` のみ。

## 構成の要点(変わりにくい事実)

- **1 コンテナ構成:** frontend と backend はどちらも Node.js で動くため、開発用コンテナは 1 つ(compose サービス `dev`)にまとめている。DB などを足す場合は compose に別サービスとして追加する。
- **Node.js のバージョン:** コンテナ・Vercel・Lambda で同じメジャーバージョンに揃える(現在の値は `docker/Dockerfile` の `FROM` を参照)。Lambda のランタイム指定(CDK など)もこれに合わせる。
- **ユーザー:** ホストと UID/GID を揃えた非 root ユーザーをビルド時に作る(`.env` の `USERID` / `GROUPID` / `USERNAME`)。バインドマウントしたファイルの所有権を保つため。node イメージ同梱の `node` ユーザーは削除して作り直している。
- **認証情報の永続化:** Claude Code・AWS CLI・Vercel CLI・GitHub CLI の設定は名前付きボリュームに置き、`down`/`up` をまたいで保持する。マウント先は `docker-compose.yml` を参照。ボリュームのマウント先は Dockerfile で先にユーザー権限で作成しておくこと(しないと root 所有で初期化される)。
- **CLI:** Vercel CLI、AWS CLI v2、GitHub CLI(`gh`)はイメージに入っている。バージョンは固定しておらず、ビルド時の最新が入る。
- **AWS リソースの管理方法(IaC):** Hono のテンプレート(`aws-lambda`)が生成する CDK で定義するもの(Lambda 関数とその公開設定)は CDK で管理する。それ以外の AWS リソースは、すべて `cfn/` の CloudFormation YAML テンプレートで管理する。同じリソースを両方で定義しないこと。

## 無料運用のための設計制約

詳細な根拠は `docs/decisions.md`。

- Lambda は **Lambda Function URL** で公開する。API Gateway は使わない(無料枠に期限があるため)。
- Lambda を **VPC に入れない**(NAT Gateway が有料のため)。DB は AWS 外の無料枠サービスを使う(選定は未決)。
- Function URL は誰でも呼べるため、**アプリ側の認証**と `reservedConcurrency` による**同時実行数の制限**を必ず入れる。
- チャットはリアルタイム不要のため、WebSocket は使わず**ポーリング**で取得する。間隔は Vercel と Lambda の呼び出し回数の無料枠から決める(試算は `docs/decisions.md`)。
- 呼び出し経路は、Next.js のサーバー側(Server Components / Route Handler)から Lambda を呼び、共有シークレットのヘッダー等で呼び出し元を限定する方式を第一候補とする。
- AWS の無料プランは 6 か月でアカウントが閉鎖される。期限内に有料プランへ移行し、月の支出上限を設定する(運用者の作業)。
- Vercel の Hobby プランは個人・非商用利用に限られる。商用なら Pro(有料)が必要。

## 次のタスク

1. `frontend/` に Next.js を作成する(`npx create-next-app@latest . --ts`)。
2. `backend/` に Hono を作成する(`npm create hono@latest .` でテンプレート `aws-lambda`)。生成される CDK のランタイム指定を Node.js のバージョン方針に合わせ、API Gateway ではなく Function URL で公開するよう変更する。
3. 両アプリ作成後、ルートに npm workspaces の `package.json` を置くか検討する(アプリ作成前に置くと生成ツールと干渉するおそれがあるため後回しにしている)。
4. frontend → backend の認証方式と、DB の選定を決める。

## 未決事項

- DB の選定(AWS 外の無料枠。候補: Neon、Supabase、TiDB Cloud Serverless など。接続数の上限に注意)。
- アプリが商用か非商用か(Vercel のプラン選択に影響)。
- frontend → backend の認証方式。
- チャットのポーリング間隔と、呼び出し回数を減らす工夫。

## 規約

- **日本語で書く:** コメント、コミットメッセージ、ドキュメントは日本語。ロケールは `ja_JP.UTF-8`。
- **コミットメッセージ:** 先頭に `[feat]` / `[fix]` などの種別を付ける(移行元リポジトリの慣習)。
- **このファイルの保守方針:** バージョン・ポート番号・マウント先などファイルを見れば分かる揮発性の事実は書き写さず、ソースファイルへの参照に留める。調査で得た料金・無料枠などの外部の事実は、日付と出典をつけて `docs/decisions.md` に書く。
