# インフラ更新の検証

## 実行方法

- `make test-infra`: version解析、状態保存、named volume取得と、隔離Gitによる配備資材・外部設定保持・失敗伝播の確認。
- 同CLI試験でプロジェクト別明示名と一時imageタグの完了時解除、未完了各phaseでの保持、参照変更時の保全、解除失敗警告、旧journal互換を確認。
  Docker操作をstubした実recover経路でも、復旧成功後のみ解除し、公開失敗では保持することを確認します。
- `make test-infra-docker`: 専用random projectで新規導入後、PG18→19とValkey更新を実行。データ、所有者、sequence、migration台帳、session値・TTL、旧volumeの保持を確認。
- Docker試験はloopbackのランダムportとnginx fixtureを使用。共有networkにpeerを1台置き、試験自身の資産だけを後片付けする。ローカル専用の使い捨てDocker環境でのみ実行する。
- Docker試験では末尾 `-1` の旧名から３サービスの明示名への切替と、更新成功後の今回の一時タグ不在も確認します。
  同一imageで再更新しても現行コンテナ・imageとDBデータが利用可能なことを確認します。

実Dockerでのワークフロー模倣、障害注入、内部journalの書換え、重複更新試験は対象外です。
過去版の実行記録は現行版の検証結果ではない。現行版の実行結果は今回の作業報告に記載する。
本番CD、リモート配備、アプリ全機能、電源断・disk fullはこの最小試験の対象外。
