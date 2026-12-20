# 設計判断と調査記録

このプロジェクトの構成を決めるまでに行った判断と、その根拠にした調査結果の記録。料金・無料枠・バージョンは **2026-12-19 時点**で公式ページと照合した値。変わりやすいため、課金に関わる判断の前には出典を再確認すること。

## 1. 構成の変遷

| 段階 | 構成 | 変更の理由 |
|---|---|---|
| 当初案 | Next.js(Vercel)+ Laravel(AWS) | — |
| 検討 | Laravel を Bref で Lambda 化 | EC2 + RDS は無料プランの 6 か月で終わるため。 |
| 決定 | Next.js(Vercel)+ Hono(Node.js / TS、AWS Lambda) | Lambda が Node.js を標準サポートしている。フロントと言語・型を揃えられる。 |

### Bref(Laravel on Lambda)を採用しなかった経緯

- Lambda は PHP を標準サポートしておらず、Bref はカスタムランタイム(Lambda レイヤー)で PHP-FPM を動かす。
- Bref v3 の公式手順は API Gateway(`httpApi`)前提で、Function URL の設定例が無い(Function URL 対応は v4 ベータ)。API Gateway の無料枠には期限がある。
- その他の制約: ファイルシステムは `/tmp` 以外読み取り専用、リクエスト 6MB 上限、API Gateway の 30 秒タイムアウト、パッケージ 250MB 上限(aws-sdk-php が大きい)。
- 参考: AWS Lambda Web Adapter(AWS 公式)を使えば Laravel も Function URL で動かせる可能性がある(未検証)。

## 2. AWS の無料枠

- **新しい無料枠(2025-07-15 以降に作成したアカウント):** 登録時に 100 ドル、サービス利用で最大 100 ドル追加、合計最大 200 ドルのクレジット。
- **無料プランの期限:** 作成から 6 か月、またはクレジットを使い切った時点の早いほう。延長不可。期限後はアカウントが停止され、データは 90 日間保持される。その間に有料プランへ移行すれば復旧できるが、移行しなければ完全に削除される。
- **有料プラン:** 月の支出上限を 20 ドルから設定できる。上限に達するとその月の残りはリソースが停止する。
- **常時無料:** 30 以上のサービスに、無料プラン・有料プランの両方で使える常時無料枠がある。
- **旧 12 か月無料枠:** 2025-07-15 より前に作成したアカウントが対象で、作成から 12 か月。2026-12 時点ではすべて期限切れと推定。
- **Lambda:** 月 100 万リクエスト、40 万 GB 秒が無料。Provisioned Concurrency には無料枠が適用されない。期限の有無は料金ページに明記なし(期限なしと推定、信頼度は中〜高)。
- **データ転送:** インターネットへの送信は全サービス合計で月 100GB まで無料。
- **API Gateway:** REST API、HTTP API とも月 100 万コールが無料。ただし最大 12 か月。→ Function URL を使う理由。
- **Lambda Function URL:** 専用料金の記載は見つからなかった。ただし「追加料金なし」の明記も見つかっていない(未検証、信頼度は中〜高)。
- **パブリック IPv4:** 1 時間 0.005 ドル(月 3.60 ドル)。無料枠の記載なし。
- **NAT Gateway:** 1 時間 0.045 ドル(月約 33 ドル)+ データ処理料金。→ Lambda を VPC に入れない理由。
- **AWS Budgets:** 予算の監視と通知は無料。アクション付きの予算は 2 件まで無料。
- **アカウント作成時の注意:** Bref のドキュメントでは「Sign up for AWS (advanced)」での作成を推奨している(「new」では AWS の「projects」になる)。FAQ に「2026 年 10 月の新しいサインアップ方式」への言及があり、詳細は未確認。

## 3. Vercel

- **Hobby プランは個人・非商用利用に限られる**(利用規約 第 4 条)。商用なら Pro(月 20 ドル)が必要。
- **Hobby の上限:** 超えても課金されず、その機能が止まる(多くは 30 日待てば再開)。チームが一時停止されて自動で戻らない場合もある。
- **Hobby の主な無料枠:** Fast Data Transfer 月 100GB、Fast Origin Transfer 月 10GB、関数の呼び出し月 100 万回、Active CPU 月 4 時間、Provisioned Memory 月 360GB 時間。関数の最大実行時間は 300 秒。
- **Node.js:** 26.x(デフォルト)、24.x、22.x に対応。

## 4. Vercel と Lambda 間の通信

- 通信そのものに専用の料金は無い。各サービスの無料枠の範囲なら 0 円。
- **パターン A(ブラウザ → Lambda を直接呼ぶ):** Vercel の枠を消費しない。Lambda 側で CORS の設定が必要。
- **パターン B(Next.js のサーバー → Lambda):** Vercel の関数呼び出しと転送量の枠を消費する。共有シークレットで呼び出し元を限定できる。**第一候補。**
- **Vercel の関数 → 外部 API の通信量(2026-12-20 調査):** 公式ドキュメントに、関数が外部 API と送受信するデータ量を計測・課金する項目は見当たらない。課金されないことの明記も無いため、推定(信頼度は中〜高)。
  - Fast Data Transfer は「CDN と訪問者の端末の間」、Fast Origin Transfer は「CDN と Vercel Functions の間」のデータ量と定義されている。関数から外部 API への通信はどちらにも当たらない。
  - ただし Fast Origin Transfer はリクエスト(ヘッダーと本文)とレスポンスの両方向を数える。Lambda から受け取ったデータをブラウザへそのまま返すと、その分は Fast Origin Transfer(Hobby は月 10GB)と Fast Data Transfer(月 100GB)を消費する。先に尽きやすいのは Fast Origin Transfer。
  - 関数が Lambda の応答を待つ時間は Active CPU には数えられないが、Provisioned Memory(GB 時間)には数えられる。Lambda のコールドスタートや遅い応答は、この枠を消費する。
  - Static IPs(Pro 以上)を有効にすると、関数からの外向き通信はすべて Private Data Transfer として計測される。Hobby では使えないため対象外。
  - Lambda 側では、Vercel へ返すレスポンスが AWS からインターネットへの送信になり、AWS のデータ転送の無料枠(月 100GB)を消費する。

## 5. Lambda の標準ランタイム

- 対応言語: Node.js(26 / 24 / 22)、Python(3.15〜3.11)、Java(25 / 21 / 17 / 11 / 8)、.NET 10、Ruby(4.0 / 3.4 / 3.3)。
- Go と Rust は OS-only ランタイム(`provided.al2023`)で動かす。PHP は非対応。
- `nodejs26.x` の廃止予定は 2029-04-30。Amazon Linux 2 は 2026-06-30 でサポート終了のため、AL2023 ベースを選ぶ。
- 言語を問わない選択肢として AWS Lambda Web Adapter(AWS 公式)がある。Function URL と API Gateway の両方に対応する。

## 6. Node.js のバージョン

- 最新の LTS は v26(Lithium、2026-05 リリース)。v24 も LTS。v27 はアルファ版。
- Docker 公式イメージ `node:26` のベースは Debian 13(trixie)。
- → コンテナ・Vercel・Lambda をすべて Node.js 26 に揃える。

## 7. Dev Container の構成(1 コンテナを選んだ理由)

- 調査した範囲では、モノレポの Dev Container に「主流」と言える方式は無かった。利用数の統計は見つかっていない。
- VS Code の公式手順の基本は「開発用コンテナ 1 つ + DB などを compose の別サービスにする」形。サービスごとに devcontainer.json を分ける方式は、上級者向けの章で選択肢として紹介されている。
- サービスごとに分ける方式を採っている事例は、フロントとバックエンドで言語が違う構成(Go + Node、Python + TS)。1 つにまとめた事例では、分けると他方のコードが見えない、git 操作がしにくいことを理由に挙げている。
- 判断基準として「全員がフロントとバックエンドの両方を触るなら 1 コンテナ、担当が分かれるなら分ける」という整理がある。
- → 両方とも Node.js で、1 人で両方を書くため、1 コンテナを採用。

## 8. チャットの配信方式(2026-12-20 判断)

- **要件:** ゲームのチャットはリアルタイムでなくてよい(`docs/about-game.md`)。
- **WebSocket を使わない理由:** Vercel の関数も Lambda Function URL も、リクエストに 1 回応答する方式で、WebSocket の常時接続を受けられない。AWS で WebSocket を使うなら API Gateway の WebSocket API になるが、API Gateway は無料枠に期限があるため使わない(2 章)。
- **決定:** ブラウザが一定間隔で新しい発言を問い合わせる**ポーリング**で実装する。外部のリアルタイム配信サービスは使わない。
- **ポーリングと無料枠の試算(推定、信頼度は中):** 第一候補の経路(4 章のパターン B)では、1 回の問い合わせが Vercel の関数呼び出し 1 回と Lambda の呼び出し 1 回を消費する。どちらも無料枠は月 100 万回。
  - 14 人が 3 秒間隔で問い合わせると 1 時間で約 1.7 万回。月に約 60 時間分しか遊べない。
  - 14 人が 10 秒間隔なら 1 時間で約 5,000 回。月に約 200 時間分。
  - ほかの操作(投票、アイテム使用、ページ表示)の呼び出しも同じ枠を消費するため、実際はこれより少ない。
  - Vercel の関数が Lambda の応答を待つ時間は Provisioned Memory の枠も消費する(4 章)。
- **呼び出し回数を減らす案(未決):** 間隔を長めにとる、タブが非表示のときは止める、夜フェーズなど発言できない時間は止める、新着が無いときは間隔を延ばす。

## 9. 途中で来なくなったプレイヤーの扱い(類似サービスの調査、2026-12-20)

ゲーム仕様の未決事項(`docs/about-game.md`)を決めるための調査。各サービスのヘルプやルールページに書かれている範囲の事実。

- **人狼ジャッジメント(公式ヘルプ、日付なし):** 昼の話し合いで発言がなかったプレイヤーは、夕方の投票の後に「突然死」する。突然死するとポイントはもらえない。一度も会話しない、途中退席は、理由(居眠り、通信障害、バッテリー切れなど)を問わず禁止行為で、複数回確認されると全国対戦への入室が規制され、頻繁ならアカウント停止。判定の時間基準は記載なし。
- **WOLF MANSION(個人運営のルールページ、日付なし):** 村の設定で突然死を有効にした場合、日付の更新時点で投票していなかった生存者が突然死する。発言の有無は条件に含まれない。突然死したプレイヤーは以後ほかの村に入れなくなる(やむを得ない事情なら解除)。ゲーム開始前に 24 時間ログインがない参加者は、自動で村を去る。
- **長期人狼サーバー(物語系)一般:** ゲーム内の 1 日を 24・48・72 時間から選べるサーバーが多く、突然死の有無を村の設定で選べるものがある(サーバー一覧ページは文字化けで詳細は未確認)。
- **Wolfy(運営のヘルプセンター、2021-07-11 更新):** 無操作が 4 分を超えると確認メッセージが出て、1 分以内に応答しないとゲームから除外され、役職が全員に公開される。ランク戦では自動で 1 時間の利用停止。
- **Wolvesville(開発ブログ、2026-07-02):** 大統領役が離脱・放置した場合、その場で死亡させず、非アクティブなプレイヤーとしてゲームに残すよう変更した。通常の離脱ペナルティは引き続き適用される(内容は記載なし)。
- **Town of Salem:** 公式の規定は見つからなかった。コミュニティの投稿(2015〜2019 年)では、生存中の離脱は「ゲームを投げる行為」として通報対象で、繰り返すと一時的に参加できなくなる、とされている(未検証)。
- **まとめ:** 主流は「一定期間、発言または投票をしないと自動で死亡させる(突然死)」と「アカウントに参加制限をかける」の組み合わせ。今回読めた範囲では、放置や離脱を理由にランクのポイントを減らす例は見つからなかった。

## 未検証の項目

- Lambda 無料枠に期限が無いこと(料金ページに明記なし)。
- Lambda Function URL に追加料金が無いこと(明記なし)。
- Vercel の関数から外部 API への通信量が課金対象にならないこと(料金ページ・ドキュメントに該当する計測項目が無いことからの推定。実際の利用量画面での確認はしていない)。
- AWS の「2026 年 10 月の新しいサインアップ方式」の詳細。

## 出典

- AWS: [Free Tier](https://aws.amazon.com/free/) / [Free Tier FAQs](https://aws.amazon.com/free/free-tier-faqs/) / [Lambda Pricing](https://aws.amazon.com/lambda/pricing/) / [Lambda runtimes](https://docs.aws.amazon.com/lambda/latest/dg/lambda-runtimes.html) / [Lambda function URLs](https://docs.aws.amazon.com/lambda/latest/dg/urls-configuration.html) / [API Gateway Pricing](https://aws.amazon.com/api-gateway/pricing/) / [EC2 On-Demand Pricing](https://aws.amazon.com/ec2/pricing/on-demand/) / [VPC Pricing](https://aws.amazon.com/vpc/pricing/) / [Budgets Pricing](https://aws.amazon.com/aws-cost-management/aws-budgets/pricing/) / [AWS Lambda Web Adapter](https://github.com/awslabs/aws-lambda-web-adapter)
- Vercel: [Pricing](https://vercel.com/pricing) / [Hobby Plan](https://vercel.com/docs/plans/hobby) / [Limits](https://vercel.com/docs/limits) / [Fair Use Guidelines](https://vercel.com/docs/limits/fair-use-guidelines) / [Terms of Service](https://vercel.com/legal/terms) / [Node.js versions](https://vercel.com/docs/functions/runtimes/node-js/node-js-versions) / [CDN pricing and usage](https://vercel.com/docs/manage-cdn-usage) / [Functions usage and pricing](https://vercel.com/docs/functions/usage-and-pricing) / [Backend egress (Academy)](https://vercel.com/academy/optimize-your-vercel-account/backend-egress)
- Bref: [Laravel getting started](https://bref.sh/docs/laravel/getting-started) / [Setup](https://bref.sh/docs/setup) / [Serverless costs](https://bref.sh/docs/serverless-costs) / [Database](https://bref.sh/docs/environment/database)
- Node.js: [Previous releases](https://nodejs.org/en/about/previous-releases) / [Docker Hub node](https://hub.docker.com/_/node)
- 類似サービス(途中で来なくなったプレイヤーの扱い): [人狼ジャッジメント 禁止行為](https://help.sorairo.jp/werewolf-judgment/05.html) / [人狼ジャッジメント よくある質問](https://help.sorairo.jp/werewolf-judment/04.html) / [WOLF MANSION ルール](https://wolfort.net/wolf-mansion/rule) / [長期人狼サーバー一覧](http://rabbit.chips.jp/rabbit/index.php?gphplog=bbs1) / [Wolfy Inactivity in game](https://help.wolfy.net/en/article/inactivity-in-game-1af3a50/) / [Wolvesville development blog](https://blog.wolvesville.com/page3/) / [Town of Salem Steam 討論: Leaving penalty](https://steamcommunity.com/app/334230/discussions/0/1499000547493209913/)
- Dev Container: [Connect to multiple containers](https://code.visualstudio.com/remote/advancedcontainers/connect-multiple-containers) / [Create a Dev Container](https://code.visualstudio.com/docs/devcontainers/create-dev-container) / [containers.dev templates](https://containers.dev/templates) / [STORES Product Blog](https://product.st.inc/entry/2024/12/27/133252) / [アドグローブブログ](https://blog.adglobe.co.jp/entry/2025/05/23/100000) / [Qiita](https://qiita.com/re_2osushi8888/items/e9df614f7b5182ae284d) / [DEV Community (Martin Pi)](https://dev.to/martin_pi/devcontainers-big-and-bold-or-small-and-smart-1i61)
