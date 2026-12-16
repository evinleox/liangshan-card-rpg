<p align="center">
  <a href="README.md">简体中文</a> · <a href="README.en.md">English</a> · <b>日本語</b>
</p>

# 梁山聚義（Liangshan Card RPG）

中国古典名作『水滸伝』を題材とした、**完全オリジナル・MIT ライセンス**の 2.5D（HD-2D）オートターン制カード RPG フルスタックプロジェクトです。**Golang 分散ゲームサーバー**、**Godot 4.7.2 マルチプラットフォーム（Android / PC）2.5D クライアント**、および権限分離された **企画向け GM ツール＆運用向けリリース配信基盤** を一体で収録しています。

## リポジトリ構成

| ディレクトリ | 技術スタック | 主な機能 |
| :--- | :--- | :--- |
| `card-game-server/` | Go 1.22 + Protobuf + MySQL + Redis | 単一プロセス `allinone` および 4 ノード分散構成（`login`/`gate`/`game`/`cross`）、UID ごとの `PlayerActor` 直列制御、**アトミック効果パイプライン**採用オートターン制戦闘エンジン、10 スロット装備・ランダムオプション・3/6 セット効果、全武将 R→SR→SSR 昇格、8 プラグインモジュール＆オンライン機能スイッチ、無停止マスターデータ熱更新 |
| `card-game-client/` | Godot 4.7.2（GDScript） | Android / PC レスポンシブ対応（`1280×720`）、3D 宋代城下町メインロビー（`song_town.glb`・対話 NPC・リアルタイム 3D 闘技場ランキングボード）、HD-2D 5vN 戦闘リプレイ（1x/2x/スキップ＋4種演出）、外部依存ゼロの純 GDScript Protobuf、オンラインアセット差し替え `AssetManager`、日中英 3 言語対応 |
| `card-game-ops/` | Go 1.22 標準ライブラリのみ | **企画向け GM パネル（`:9090`）**（JSON テーブル熱更新・検証失敗時自動ロールバック・機能スイッチ）と **運用向けリリース配信基盤（`:9091`）**（ノード死活監視・SHA256 パッケージ配布・`deploy-agent` ホワイトリスト更新/ロールバック）を別プロセス・別ポートで完全分離 |

## クイックスタート

### 1. ゲームサーバー起動（外部 DB 不要の `allinone` モード）
```bash
cd card-game-server
go run ./cmd/allinone
```

### 2. GM パネル（`:9090`）およびリリース配信基盤（`:9091`）の起動
```bash
cd card-game-ops
go run ./cmd/gm-panel -addr :9090 -configs ../card-game-server/configs -admin-url http://127.0.0.1:8080
go run ./cmd/release-panel -addr :9091
```

### 3. Godot 4.7.2 クライアントの起動
Godot 4.7.2 で `card-game-client/project.godot` を開き、`F5` で実行できます（オフラインデモモードとローカル Go サーバー接続の両方に対応）。

## オープンソースとライセンス表記
- すべてのソースコードは **MIT License** に基づくオリジナル実装です。
- 『水滸伝』の登場人物はパブリックドメインの古典文学であり、`card-game-client/assets/art/` 内のサンプル立ち絵・UI 素材は AI 支援により生成されたデモ用アセットです。
