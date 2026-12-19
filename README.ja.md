[English](README.md) | **日本語** | [简体中文](README.zh-CN.md)

# AGY Remote (`agy_remote` · v2.9.12)

> **Google Antigravity 向けクロスプラットフォーム・リモート制御ハブ**  
> **Edge Gateway + ステートレス Node Agent** 分離アーキテクチャと、Windows デスクトップ・Android・Web / iOS PWA 対応の **日英中3言語 Flutter クライアント** を提供します。

[インタラクティブ紹介ページ & デモ (docs/index.html)](docs/index.html)

---

## v2.9.12 の主な新機能

- **日英中3言語 UI とロケール別フォント最適化**：言語設定に応じて最適なフォント候補を自動切り替え（統一／使い分けモード対応）。
- **ネイティブ LaTeX 数式レンダリング**：`flutter_math_fork` によりブロック数式（`$$...$$`, `\[...\]`）とインライン数式（`$...$`, `\(...\)`）を綺麗に描画（通貨表記やコードブロックは誤変換せず保護）。
- **5ステップ導入ウィザード**：ログイン前から開けるガイドを搭載。1台構成／複数台構成・OS・エンジンに応じた手順と `user add` / `pair_cli` コマンドを自動生成します。
- **ネイティブ `/btw` 分岐・4D 差分レビュー**：メイン会話を妨げないサイド質問分岐、インラインコメント付き Diff レビュー、リモート PTY ターミナル、Windows 転送カプセルを搭載。

---

## 対応プラットフォームと配布形態

| 役割 | プラットフォーム | 対応状況 | 備考 |
|---|---|---|---|
| **ホストノード** | **Windows 10 / 11** | 対応 | GUI **Windows トレイノードアプリ**（IDE / CLI）を提供。リモートで公式アカウント切替を使う場合は `agy` CLI も導入してください。 |
| **ホストノード** | **Linux** | 対応 | トレイアプリはありません。Python CLI でペアリングし `systemd` サービスとして常駐させます（IDE / ヘッドレス CLI）。 |
| **ホストノード** | **macOS** | 現在未対応 | macOS ホストノードは未対応です。Mac からは Web 版で Windows / Linux ノードを操作できます。 |
| **クライアント** | **Windows デスクトップ** | 対応 | 3ペイン統合ワークスペース・システムトレイ常駐・ノード間ドラッグ＆ドロップ対応「転送カプセル」。 |
| **クライアント** | **Android** | 対応 | ネイティブ APK。ホーム画面ウィジェット・システムダウンローダー・フォアグラウンド通知に対応。 |
| **クライアント** | **Web ブラウザ** | 対応 | Edge Gateway（`:8768`）がそのまま配信するため、追加インストール不要です。 |
| **クライアント** | **iOS** | Web / PWA のみ | iOS ネイティブアプリは未対応です。Safari で Gateway URL を開き **「ホーム画面に追加」** をご利用ください。 |

---

## クイックスタート（0 から接続まで）

### 事前準備

1. **対象 PC 側で Antigravity を準備**：操作したい PC に Antigravity を導入しログインしておきます（IDE モードは起動したまま、CLI モードは `agy` の事前ログインが必要）。
2. **Python 3.11+**（Gateway / Linux ホスト側）。
3. **ネットワーク設定（Tailscale または独自ドメイン）**：
   - **仮想LAN（推奨）**：**Tailscale**・**ZeroTier**（独自 Moon リレー対応）・**EasyTier** などで端末間を接続し、ポート公開なしでプライベート IP を取得します（複数 NIC がある場合は `pair_cli` に `--ip <仮想IP>` を指定可能）。
   - **独自ドメイン**：`:8768` への HTTPS リバースプロキシを設定し、ログイン画面の **「ゲートウェイアドレスを設定」** に `https://<ドメイン>` を入力します。
   - **ファイアウォール**：スマホから接続できない場合は、TCP ポート `8768`（Gateway）と `8765`（Node Agent）の許可を確認してください。

---

### パターン A：1台のみ遠隔操作する（専用サーバー不要）

操作したい PC 1台だけで Gateway とノードの両方を起動できます：

```bash
cd server
pip install -e .

# 1. 初期設定ファイルを生成（既定は 127.0.0.1；LAN/仮想LAN 直結時は --host <仮想LAN IP> または 0.0.0.0、HTTPS 配下は --cookie-secure を指定）
python server.py init

# 2. 最初の管理者ユーザーを作成
python server.py user add --username admin --password "<YOUR_PASSWORD>" --role admin

# 3. Edge Gateway を起動（ポート 8768；外部接続時は --host <仮想LAN IP> または 0.0.0.0 を追加）
python server.py gateway --port 8768
```

- **Windows の場合**：**Windows トレイノードアプリ** を起動し、`http://<仮想LAN IP>:8768` でログイン後、**「設定 → ノードと電源」** からワンクリックでローカル連携します。
- **Linux の場合**：同じ端末（または `systemd --user`）でノードも起動します：
  ```bash
  python server.py agent --platform linux --engine cli
  ```

---

### パターン B：複数台の PC を管理する（常駐ゲートウェイ構成）

1. 常時稼働する 1 台（Linux 機など）でパターン A の手順どおり **Edge Gateway** を起動します。
2. アプリから Gateway にログインし、**「設定 → ノードと電源」** で **6桁のペアリングコード** を発行します。
3. 操作したい各 PC を連携します：
   - **Windows PC**：**Windows トレイノードアプリ** を起動し、Gateway URL と 6桁コードを入力。
   - **Linux PC**：CLI でペアリング後、ノードを起動します：
     ```bash
     python -m agy_hub.agent.pair_cli --gateway http://<GATEWAY_IP>:8768 --code <6桁コード>
     python server.py agent --config ~/.config/tetrasync/agent_config.json --platform linux --engine cli
     ```

---

## セキュリティ設計

- **認証とセッション**：ユーザーごとのランダムソルト付き `scrypt` ハッシュ、`hmac.compare_digest` による定数時間比較、ログイン試行レート制限、独自 2 部構成 HMAC-SHA256 署名付き短寿命アクセストークン + 失効可能なリフレッシュトークン（Web は `HttpOnly; SameSite=Lax` ローテーション Cookie、HTTPS 運用時は `cookie_secure: true`；ネイティブは `FlutterSecureStorage`）。
- **ゼロトラストノード通信**：Node Agent 自体はユーザー資格情報を持たず、すべてのプロキシ通信を **HMAC-SHA256** と **60秒** リプレイ防止ウィンドウで検証します。
- **サンドボックスと署名付きチケット**：ファイルダウンロード・メディア再生は **600秒** 有効な単一ファイル署名チケットを使用し、`RootRegistry` により機密ファイルへのアクセスを遮断します。
