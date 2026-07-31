# SphericalFluid

[English](../README.md) | [日本語](README.md)

球面調和関数ライブラリ **LUX.SphericalHarmonics** を用いて、球面上の２次元非圧縮流体（順圧渦度方程式）を球面調和スペクトル変換法で解き、渦度場を 3D 地球儀上の色付き起伏としてリアルタイム表示する FMX デモアプリケーション。

<!-- TODO: screenshot -->

## 利用ライブラリ

* [**LUX**](https://github.com/LUXOPHIA/LUX) ：ベクトル・行列・複素数などの基礎数学型を提供する LUXOPHIA の標準ライブラリ。
* [**LUX.FMX.Graphics.D3**](https://github.com/LUXOPHIA/LUX.FMX.Graphics.D3) ：FireMonkey フレームワークをベースとした 3D グラフィックス補助ライブラリ。
* [**LUX.Sphere**](https://github.com/LUXOPHIA/LUX.Sphere) ：球面 $S^2$・$S^3$ 上のシェイプ・曲線・重心演算を扱う球面幾何ライブラリ。
* [**LUX.SphericalHarmonics**](https://github.com/LUXOPHIA/LUX.SphericalHarmonics) ：球面調和関数とルジャンドル陪関数のライブラリ。

## 1. 概要と特徴

* **スペクトル変換法**：渦度場を三角切断 $T_N$（$N$ = 21／42／85／170、実行時に選択可能）の球面調和関数で展開する。逆ラプラシアンはスペクトル空間で厳密。
* **無エイリアス変換格子**：２次の非線形項は、経度 $I \ge 3N+1$・Gauss 緯度 $J \ge (3N+1)/2$ を満たす変換格子上で評価するため、切断内のモードにエイリアシング誤差が一切生じない [3]。
* **無拡散**：粘性項・フィルタ項を一切含まない（超粘性フィルタはオプション・既定オフ）。非線形項のフラックス形式＋部分積分による評価により、エネルギーとエンストロフィーがともに保存される。**数値拡散はゼロ**であり、残るのは RK4 時間積分の切断誤差のみ。
* **表示**：渦度を球の頂点半径の起伏（山＝正、谷＝負）として表現し、青（谷）→ 白（零）→ 赤（山）のグラデーションで彩色する。表示メッシュは常に 256 × 128 で、シミュレーション係数からスペクトル合成（帯域制限補間＝厳密）するため低解像度でも滑らか。法線は球面調和展開の**解析微分** $\partial\zeta/\partial\theta$・$\partial\zeta/\partial\lambda$ から計算し、起伏には $\tanh$ 写像（微分連続）を用いる。カメラは軌道回転し、ライトはワールド空間に固定。
* 情報欄にはエネルギーとエンストロフィーの相対変化が常時表示され、保存性（無拡散性）をリアルタイムに確認できる。
* 球面調和関数の各基底関数を可視化する姉妹アプリケーションとして [SphericalHarmonics](https://github.com/LUXOPHIA/SphericalHarmonics) がある [9]。

### 1.1 検証（コンソールテスト）

| 項目 | 結果 |
|---|---|
| 変換の往復誤差（T170） | ~1e-13 |
| Rossby 波の位相速度 vs 解析解 | 機械精度で一致 |
| エネルギー／エンストロフィー保存（T85・50 step） | ~1e-12 |

## 2. 数学的背景

### 2.1 支配方程式

本モデルは、球面全域が液体（陸地なし）の非発散２次元流体を、渦度 $\zeta$ を唯一の予報変数とする**順圧渦度方程式** [1] のフラックス形式で記述する：

```math
\frac{\partial \zeta}{\partial t} = -\nabla\cdot\bigl(\mathbf{v}\,(\zeta + f)\bigr),
\qquad f = 2\Omega\mu
\tag{1}
```

```math
\nabla^{2}\Psi = \zeta,
\qquad \mathbf{v} = \mathbf{k}\times\nabla\Psi
\tag{2}
```

ここで $\Psi$ は流線関数、$\mathbf{v}$ は水平速度、$\Omega$ は自転角速度、$\lambda$ は経度、$\varphi$ は緯度、$\mu = \sin\varphi = \cos\theta$、$\mathbf{k}$ は局所鉛直単位ベクトルである。球半径は $1$ に規格化する。

### 2.2 球面調和展開

渦度を三角切断 $T_N$ の球面調和関数 [4] で展開する：

```math
\zeta(\lambda,\mu,t) = \sum_{m=-N}^{N}\ \sum_{n=|m|}^{N} \zeta_{n}^{m}(t)\,Y_{n}^{m}(\lambda,\mu),
\qquad
Y_{n}^{m}(\lambda,\mu) = \tilde{P}_{n}^{m}(\mu)\,e^{im\lambda}
\tag{3}
```

ここで $\tilde{P}_n^m$ は正規化随伴 Legendre 関数 [5]

```math
\tilde{P}_{n}^{m}(\mu) = \sqrt{\frac{2n+1}{2}\,\frac{(n-m)!}{(n+m)!}}\;P_{n}^{m}(\mu),
\qquad
\int_{-1}^{1} \tilde{P}_{n}^{m}(\mu)\,\tilde{P}_{n'}^{m}(\mu)\,d\mu = \delta_{nn'}
\tag{4}
```

であり、その値テーブルは LUX.SphericalHarmonics ライブラリの４項漸化式エンジン `TNALFsTerm4` で生成する。$\zeta$ は実数場なので $\zeta_n^{-m} = (\zeta_n^m)^{*}$ が成り立ち、$m \ge 0$ のみを保持する。

球面調和関数は $S^2$ 上のラプラシアンの固有関数である：

```math
\nabla^{2} Y_{n}^{m} = -\,n(n+1)\,Y_{n}^{m}
\tag{5}
```

したがってラプラシアンはスペクトル空間で**対角**となり、$(2)$ の逆変換は厳密に

```math
\Psi_{n}^{m} = -\frac{\zeta_{n}^{m}}{n(n+1)} \qquad (n \ge 1),
\qquad \Psi_{0}^{0} = 0
\tag{6}
```

と書ける（`TSHFluid.Tendency` で実装）。

### 2.3 スペクトル変換法

$(1)$ の右辺の１回の評価（スペクトル変換法 [2][8]）は次の手順で行う：

1. **合成**（スペクトル → 格子）：$\zeta$ と擬似速度

```math
U = u\cos\varphi = -(1-\mu^{2})\frac{\partial\Psi}{\partial\mu},
\qquad
V = v\cos\varphi = \frac{\partial\Psi}{\partial\lambda}
\tag{7}
```

を変換格子上に合成する（`Synthesize`・`SynthesizeUV`）。経度は等間隔格子＋FFT、緯度は Gauss-Legendre ノード $\mu_j$（$P_J$ の零点、Newton 法で計算）を用いる。

2. **格子上のフラックス**：$A = U(\zeta+f)$、$B = V(\zeta+f)$ を計算し、最大風速を CFL 条件のために記録する。

3. **フラックス発散の解析**（格子 → スペクトル、`AnalyzeFluxDiv`）：$\tilde{P}_n^m$ に対する部分積分により、発散

```math
\nabla\cdot\bigl(\mathbf{v}\,\zeta_a\bigr)
= \frac{1}{1-\mu^{2}}\frac{\partial A}{\partial\lambda}
+ \frac{\partial B}{\partial\mu}
\tag{8}
```

をスペクトル空間で厳密に得る。緯度積分には Gauss-Legendre 求積 [6] を用いる（帯域制限関数に対して厳密）。

非線形性は２次なので、格子サイズを

```math
I \ge 3N+1, \qquad J \ge \frac{3N+1}{2}
\tag{9}
```

（3/2 無エイリアス則 [3]、`TSHTransform.FitGrid` で保証）と選べば、切断内のモードから**すべての**エイリアシング誤差が除去される。これとフラックス形式 $(8)$ の組み合わせにより、半離散スキームはエネルギーとエンストロフィーを厳密に保存する。

### 2.4 時間積分と保存量

時間積分は古典的４次 Runge-Kutta 法 [7]（`TSHFluid.Step`）：

```math
\zeta^{t+\Delta t} = \zeta^{t} + \frac{\Delta t}{6}\bigl(k_1 + 2k_2 + 2k_3 + k_4\bigr)
\tag{10}
```

刻み幅は CFL 型条件（`SuggestDt`）

```math
\Delta t = \frac{C}{N\,\max(V_{\max},\,0.1)}, \qquad C = 0.5
\tag{11}
```

で制限する。保存量の診断はスペクトル係数から直接評価する運動エネルギーとエンストロフィーである：

```math
E = \tfrac{1}{2}\int_{S^2} |\nabla\Psi|^{2}\,dS
  = \pi \sum_{n,m} (2-\delta_{m0})\,\frac{|\zeta_{n}^{m}|^{2}}{n(n+1)},
\qquad
Z = \tfrac{1}{2}\int_{S^2} \zeta^{2}\,dS
  = \pi \sum_{n,m} (2-\delta_{m0})\,|\zeta_{n}^{m}|^{2}
\tag{12}
```

オプションの超粘性フィルタ（既定**オフ**＝完全無拡散）は、各ステップ後に高波数を緩和する：

```math
\zeta_{n}^{m} \leftarrow \zeta_{n}^{m}\,
\exp\!\left[-50\,\Delta t\left(\frac{n(n+1)}{N(N+1)}\right)^{8}\right]
\tag{13}
```

初期条件（`InitRandom`）は、大規模スケール $3 \le n \le 8$ に Gauss 乱数の渦度を与え、RMS 風速 $= 1$ に正規化する。

### 2.5 表示の数学

表示用の合成器（`Loose` モードの `TSHTransform`：標本化条件 $I \ge 2N+2$ のみを要求）は、係数を固定の 256 × 128 メッシュ上に再合成する。曲面は動径方向の起伏

```math
\mathbf{P}(\theta,\lambda) = f\,\hat{\mathbf{r}},
\qquad
f = R\Bigl(1 + a\tanh\frac{\zeta}{s}\Bigr)
\tag{14}
```

であり、係数から合成した解析微分 $\partial\zeta/\partial\theta$・$\partial\zeta/\partial\lambda$（`SynthesizeGrad`）を用いた厳密な法線は

```math
\mathbf{N} \propto f\,\hat{\mathbf{r}}
- \frac{\partial f}{\partial\theta}\,\hat{\boldsymbol{\theta}}
- \frac{1}{\sin\theta}\frac{\partial f}{\partial\lambda}\,\hat{\boldsymbol{\lambda}}
\tag{15}
```

となる（`TFluidSphere3D.MakeGeometry` で実装）。

## 3. アーキテクチャ

```
［所有］メインフォーム → シーン・ソルバ・表示用合成器

・TFormMain (Main.pas)
  ┣・TWorld3D                        ･･･ 3D シーン (LUX.FMX.Graphics.D3)
  ┃  ┣・TCamera3D
  ┃  ┗・TLight3D ×3
  ┣・TFluidSphere3D                  ･･･ 起伏メッシュ (FluidSphere.pas)
  ┃  ┗・SetGrid / SetField          ･･･ 頂点・解析法線・パレットテクスチャ
  ┣・TSHFluid                        ･･･ 渦度方程式ソルバ (LUX.SH.Fluid)
  ┃  ┣・Tendency / Step(RK4) / Energy / Enstrophy / SuggestDt
  ┃  ┗・TSHTransform                ･･･ 球面調和変換 (LUX.SH.Transform)
  ┃     ┣・Synthesize / SynthesizeUV / SynthesizeGrad
  ┃     ┣・Analyze / AnalyzeFluxDiv ･･･ (Gauss-Legendre 格子＋FFT・TTask)
  ┃     ┗・TNALFsTerm4              ･･･ 正規化随伴 Legendre (LUX.NALFs.Term4)
  ┗・TSHTransform (Loose)            ･･･ 表示用合成器 256×128

［継承］起伏メッシュのシェイプ

・TF3DShaper                          ･･･ (LUX.FMX.Graphics.D3)
  ┗・TFluidSphere3D                  ･･･ (FluidSphere.pas)
```

```
・SphericalFluid/
  ┣・SphericalFluid.dpr / .dproj ･･･ プロジェクト（FMX アプリケーション）
  ┣・Main.pas / Main.fmx         ･･･ メインフォーム：UI・シーン・アニメーション
  ┣・FluidSphere.pas             ･･･ TFluidSphere3D：渦度起伏の球面シェイプ
  ┗・_LIBRARY/LUXOPHIA/
     ┣・LUX.SH.Transform.pas     ･･･ 球面調和変換エンジン（開発中）
     ┣・LUX.SH.Fluid.pas         ･･･ 渦度方程式ソルバ（開発中）
     ┣・LUX/                     ･･･ 基礎数学（ベクトル・行列・複素数）
     ┣・LUX.FMX.Graphics.D3/     ･･･ FMX 3D シーン補助（TWorld3D・TF3DShaper）
     ┣・LUX.Sphere/              ･･･ 球面シェイプ
     ┗・LUX.SphericalHarmonics/  ･･･ ALFs/NALFs テーブル
```

GitHub 上のライブラリ subtree：
[LUX](https://github.com/LUXOPHIA/LUX) ・
[LUX.FMX.Graphics.D3](https://github.com/LUXOPHIA/LUX.FMX.Graphics.D3) ・
[LUX.Sphere](https://github.com/LUXOPHIA/LUX.Sphere) ・
[LUX.SphericalHarmonics](https://github.com/LUXOPHIA/LUX.SphericalHarmonics)

`LUX.SH.Transform` エンジンは緯度ループを `TTask` で並列化し（コア数チャンク分割）、スクラッチバッファをすべて事前確保するため、ワーカー内でのメモリ確保はゼロである。

## 4. 使い方・操作

| UI | 機能 |
|---|---|
| 解像度 | T21／T42／**T85（既定）**／T170（三角切断／変換格子） |
| 再初期化 | 大規模スケール（$3 \le n \le 8$）の乱数渦度場から再スタート |
| 自転角速度 $\Omega$ | Coriolis 項（$\beta$ 効果 → Rossby 波・帯状流） |
| 起伏倍率 | 山谷の高さ |
| 時間スケール | 実時間１秒あたりのシミュレーション時間 |
| 超粘性フィルタ | 高波数の緩和 $(13)$（既定オフ＝完全無拡散） |
| マウス左ドラッグ | 視点回転 |

情報欄には FPS・シミュレーション時刻・最大風速と、エネルギー・エンストロフィー $(12)$ の相対変化が常時表示される。

## 5. ビルド

RAD Studio（Delphi 13）で `SphericalFluid.dproj` を開いてビルドする。プロジェクトに定義されたターゲットプラットフォームは **Win32** と **Win64**（主ターゲットは Win64）。

コマンドラインの場合：

```bash
dcc64 -B -$O+ -U"%BDS%\lib\win64\release" -R"%BDS%\lib\win64\release" -NSSystem;System.Win;Winapi -EWin64\Release -NUWin64\Release SphericalFluid.dpr
```

## 6. 参考文献

1. [Barotropic vorticity equation — Wikipedia](https://en.wikipedia.org/wiki/Barotropic_vorticity_equation)
2. Bourke, W. (1972): [An Efficient, One-Level, Primitive-Equation Spectral Model](https://doi.org/10.1175/1520-0493(1972)100%3C0683:AEOLPE%3E2.3.CO;2). *Monthly Weather Review*, **100**, 683–689.
3. Orszag, S. A. (1970): [Transform Method for the Calculation of Vector-Coupled Sums: Application to the Spectral Form of the Vorticity Equation](https://doi.org/10.1175/1520-0469(1970)027%3C0890:TMFTCO%3E2.0.CO;2). *Journal of the Atmospheric Sciences*, **27**, 890–895.
4. [球面調和関数 — Wikipedia](https://ja.wikipedia.org/wiki/%E7%90%83%E9%9D%A2%E8%AA%BF%E5%92%8C%E9%96%A2%E6%95%B0)
5. [ルジャンドルの陪多項式 — Wikipedia](https://ja.wikipedia.org/wiki/%E3%83%AB%E3%82%B8%E3%83%A3%E3%83%B3%E3%83%89%E3%83%AB%E3%81%AE%E9%99%AA%E5%A4%9A%E9%A0%85%E5%BC%8F)
6. [Gauss–Legendre quadrature — Wikipedia](https://en.wikipedia.org/wiki/Gauss%E2%80%93Legendre_quadrature)
7. [ルンゲ＝クッタ法 — Wikipedia](https://ja.wikipedia.org/wiki/%E3%83%AB%E3%83%B3%E3%82%B2%EF%BC%9D%E3%82%AF%E3%83%83%E3%82%BF%E6%B3%95)
8. Hack, J. J. and Jakob, R. (1992): Description of a Global Shallow Water Model Based on the Spectral Transform Method. *NCAR Technical Note* NCAR/TN-343+STR.
9. [SphericalHarmonics](https://github.com/LUXOPHIA/SphericalHarmonics) — 球面調和関数の 3D 表示アプリ（LUXOPHIA）。

## 💖 [Embarcadero](https://www.embarcadero.com/jp/) [**Delphi**](https://www.embarcadero.com/jp/products/delphi)
ネイティブなクロスプラットフォームアプリを開発するための統合開発環境（ＩＤＥ）。
### Free Download: [**Delphi** Community Edition](https://www.embarcadero.com/jp/products/delphi/starter)
