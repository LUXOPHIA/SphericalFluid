unit LUX.SH.Transform;

// 球面調和変換（スペクトル変換法）
// ・緯度：Gauss-Legendre 格子（ノード＝Legendre 多項式の零点）
// ・経度：等間隔格子＋FFT
// ・三角切断 TN に対し LonN ≥ 3N+1, LatN ≥ (3N+1)/2 を満たす格子を用いることで
//   ２次の非線形項が厳密に無エイリアスとなる（変換法／ゼロパディング 3/2 ルール）。
// ・正規化随伴 Legendre 関数の値テーブルは LUX.NALFs（TNALFsTerm4）により生成。

interface //#################################################################### ■

uses System.SysUtils, System.Classes, System.Math, System.Threading,
     LUX,
     LUX.Complex,
     LUX.NALFs,
     LUX.NALFs.Term4;

type //$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 T Y P E 】

     //$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 C L A S S 】

     //%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%% TSHTransform

     TSHTransform = class
     private
     protected
       _DegN  :Integer;                // 三角切断次数 N
       _LonN  :Integer;                // 経度格子数（２の冪）
       _LatN  :Integer;                // 緯度格子数（Gauss ノード数）
       _SpecN :Integer;                // スペクトル係数の個数 (N+1)(N+2)/2
       _MOfs  :TArray<Integer>;        // 各次数 m の係数列の先頭位置
       _Mus   :TArray<Double>;         // Gauss ノード μj = sinφ（北→南）
       _Wes   :TArray<Double>;         // Gauss 重み wj（Σwj = 2）
       _Ps    :TArray<Double>;         // 正規化随伴 Legendre 関数        P~n^m(μj)
       _Hs    :TArray<Double>;         // 微分テーブル Hn^m = (1-μ²)dP~n^m/dμ
       ///// F F T
       _BitR  :TArray<Integer>;
       _TwC   :TArray<Double>;
       _TwS   :TArray<Double>;
       ///// S C R A T C H （並列ワーカー内での動的確保を避けるための事前確保領域）
       _W1, _W2, _W3, _W4, _W5, _W6 :TArray<Double>;   // [ LatN × LonN ]
       _FaR, _FaI :TArray<Double>;           // Fourier 係数平面 [ LatN × (DegN+1) ]
       _FbR, _FbI :TArray<Double>;
       _AcR, _AcI :TArray<Double>;           // 集積用 [ (DegN+1) × (DegN+1) ]
       _IsPar :Boolean;
       ///// M E T H O D
       procedure InitGauss;
       procedure InitTable;
       procedure InitFFT;
       procedure RunFFT( const Re_,Im_:TArray<Double>; const Ofs_:Integer; const Inv_:Boolean );
       procedure ParFor( const N_:Integer; const Proc_:TProc<Integer> );
     public
       // Loose_=True：合成（表示）専用。無エイリアス条件の代わりに
       // 標本化条件 LonN ≥ 2N+2 のみを要求する。
       constructor Create( const DegN_,LonN_,LatN_:Integer; const Loose_:Boolean = False );
       destructor Destroy; override;
       ///// P R O P E R T Y
       property DegN  :Integer        read _DegN ;
       property LonN  :Integer        read _LonN ;
       property LatN  :Integer        read _LatN ;
       property SpecN :Integer        read _SpecN;
       property Mus   :TArray<Double> read _Mus  ;
       property Wes   :TArray<Double> read _Wes  ;
       ///// M E T H O D
       class procedure FitGrid( const DegN_:Integer; out LonN_,LatN_:Integer );
       function SpecIdx( const M_,N_:Integer ) :Integer; inline;
       // スペクトル → 格子：G(λ,μ) = Σ C[n,m] P~n^m(μ) e^{imλ}
       procedure Synthesize( const C_:TArray<TDoubleC>; const G_:TArray<Double> );
       // 場と勾配の同時合成（球面調和関数の解析微分：厳密な勾配）
       //   Gt = ∂G/∂θ = -(1/sinθ)(1-μ²)∂G/∂μ,  Gl = ∂G/∂λ
       procedure SynthesizeGrad( const C_:TArray<TDoubleC>; const G_,Gt_,Gl_:TArray<Double> );
       // 流線関数 Ψ から速度場 U = u cosφ, V = v cosφ（球半径 = 1）
       //   U = -(1-μ²)∂Ψ/∂μ,  V = ∂Ψ/∂λ
       procedure SynthesizeUV( const Psi_:TArray<TDoubleC>; const U_,V_:TArray<Double> );
       // 格子 → スペクトル（Gauss 求積：帯域制限関数に対して厳密）
       procedure Analyze( const G_:TArray<Double>; const C_:TArray<TDoubleC> );
       // ベクトル場 (A,B)（A = X cosφ, B = Y cosφ 形式）の発散
       //   D = (1/(1-μ²))∂A/∂λ + ∂B/∂μ  のスペクトル係数（部分積分による厳密評価）
       procedure AnalyzeFluxDiv( const A_,B_:TArray<Double>; const D_:TArray<TDoubleC> );
     end;

//$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 R O U T I N E 】

implementation //############################################################### ■

//$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 R O U T I N E 】

function MakeRangeWorker( const A_,B_:Integer; const Proc_:TProc<Integer> ) :TProc;
begin
     Result := procedure
               var
                  I :Integer;
               begin
                    for I := A_ to B_ do Proc_( I );
               end;
end;

//$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 C L A S S 】

//%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%% TSHTransform

//&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&& protected

//////////////////////////////////////////////////////////////////// M E T H O D

// Gauss-Legendre ノードと重み（Newton 法）
// 正規直交 Legendre 多項式 P~n（∫P~n² dμ = 1）の漸化式による。
procedure TSHTransform.InitGauss;
var
   J, K, N, I :Integer;
   X, X0, Q0, Q1, Q2, QM, E0, E1, EJ, EJ1, H :Double;
begin
     J := _LatN;

     SetLength( _Mus, J );
     SetLength( _Wes, J );

     EJ  :=   J       / Sqrt( 4.0 *   J       *   J       - 1 );  // εJ
     EJ1 := ( J + 1 ) / Sqrt( 4.0 * ( J + 1 ) * ( J + 1 ) - 1 );  // εJ+1

     for K := 0 to J-1 do
     begin
          X := Cos( Pi * ( K + 0.75 ) / ( J + 0.5 ) );

          I := 0;

          repeat
               Q0 := 1 / Sqrt( 2 );      // P~0
               Q1 := Sqrt( 1.5 ) * X;    // P~1
               QM := 0;
               E0 := 1 / Sqrt( 3 );      // ε1

               for N := 2 to J+1 do
               begin
                    E1 := N / Sqrt( 4.0 * N * N - 1 );

                    Q2 := ( X * Q1 - E0 * Q0 ) / E1;

                    QM := Q0;  Q0 := Q1;  Q1 := Q2;  E0 := E1;
               end;

               // QM = P~J-1, Q0 = P~J, Q1 = P~J+1
               // H = (1-μ²)dP~J/dμ = -J εJ+1 P~J+1 + (J+1) εJ P~J-1
               H := - J * EJ1 * Q1 + ( J + 1 ) * EJ * QM;

               X0 := X;
               X  := X - Q0 * ( 1 - X * X ) / H;

               Inc( I );
          until ( Abs( X - X0 ) < 1E-15 ) or ( I = 100 );

          _Mus[ K ] := X;
          _Wes[ K ] := ( 2.0 * J + 1 ) * ( 1 - X * X ) / ( H * H );  // w = (2J+1)(1-μ²)/H²
     end;
end;

//------------------------------------------------------------------------------

// P~ と H のテーブルを生成（LUX.NALFs.Term4 を利用）
procedure TSHTransform.InitTable;
var
   W1, M :Integer;
begin
     SetLength( _MOfs, _DegN+1 );

     _SpecN := 0;
     for M := 0 to _DegN do
     begin
          _MOfs[ M ] := _SpecN;

          _SpecN := _SpecN + ( _DegN - M + 1 );
     end;

     SetLength( _Ps, _LatN * _SpecN );
     SetLength( _Hs, _LatN * _SpecN );

     W1 := _DegN + 1;  // テーブル生成は N+1 次まで必要

     TParallel.&For( 0, _LatN-1,
          procedure( J:Integer )
          var
             NA :TNALFsTerm4;
             M, N, K :Integer;
             EA, EB, PU, PD :Double;
          begin
               NA := TNALFsTerm4.Create;
               try
                    NA.DegN := W1;
                    NA.X    := _Mus[ J ];

                    for M := 0 to _DegN do
                    begin
                         K := J * _SpecN + _MOfs[ M ];

                         for N := M to _DegN do
                         begin
                              _Ps[ K ] := NA[ N, M ];

                              // Hn^m = -n εn+1^m P~n+1^m + (n+1) εn^m P~n-1^m
                              //   εn^m = √((n²-m²)/(4n²-1))
                              EA := Sqrt( ( 1.0 * ( N + 1 ) * ( N + 1 ) - 1.0 * M * M )
                                        / ( 4.0 * ( N + 1 ) * ( N + 1 ) - 1 ) );

                              PU := NA[ N+1, M ];

                              if N > M then
                              begin
                                   EB := Sqrt( ( 1.0 * N * N - 1.0 * M * M )
                                             / ( 4.0 * N * N - 1 ) );
                                   PD := NA[ N-1, M ];
                              end
                              else
                              begin
                                   EB := 0;
                                   PD := 0;
                              end;

                              _Hs[ K ] := - N * EA * PU + ( N + 1 ) * EB * PD;

                              Inc( K );
                         end;
                    end;
               finally
                    NA.Free;
               end;
          end );
end;

//------------------------------------------------------------------------------

procedure TSHTransform.InitFFT;
var
   I, J, B, H :Integer;
   A :Double;
begin
     SetLength( _BitR, _LonN );

     for I := 0 to _LonN-1 do
     begin
          J := 0;  B := I;  H := _LonN shr 1;

          while H > 0 do
          begin
               J := ( J shl 1 ) or ( B and 1 );

               B := B shr 1;  H := H shr 1;
          end;

          _BitR[ I ] := J;
     end;

     H := _LonN div 2;

     SetLength( _TwC, H );
     SetLength( _TwS, H );

     for I := 0 to H-1 do
     begin
          A := Pi2 * I / _LonN;

          _TwC[ I ] := Cos( A );
          _TwS[ I ] := Sin( A );
     end;
end;

//------------------------------------------------------------------------------

// 複素 FFT（Inv_=False：e^{-iθ}／Inv_=True：e^{+iθ}、スケーリングなし）
// Re_[Ofs_..Ofs_+LonN-1], Im_[同] を対象とする。
procedure TSHTransform.RunFFT( const Re_,Im_:TArray<Double>; const Ofs_:Integer; const Inv_:Boolean );
var
   I, J, L, H, S, I0, P, Q, T :Integer;
   WR, WI, TR, TI, D :Double;
begin
     for I := 0 to _LonN-1 do
     begin
          J := _BitR[ I ];

          if J > I then
          begin
               D := Re_[ Ofs_+I ];  Re_[ Ofs_+I ] := Re_[ Ofs_+J ];  Re_[ Ofs_+J ] := D;
               D := Im_[ Ofs_+I ];  Im_[ Ofs_+I ] := Im_[ Ofs_+J ];  Im_[ Ofs_+J ] := D;
          end;
     end;

     L := 2;
     while L <= _LonN do
     begin
          H := L div 2;
          S := _LonN div L;

          I0 := 0;
          while I0 < _LonN do
          begin
               for P := Ofs_ + I0 to Ofs_ + I0 + H - 1 do
               begin
                    T := ( P - Ofs_ - I0 ) * S;

                    WR := _TwC[ T ];

                    if Inv_ then WI := +_TwS[ T ]
                            else WI := -_TwS[ T ];

                    Q := P + H;

                    TR := Re_[ Q ] * WR - Im_[ Q ] * WI;
                    TI := Re_[ Q ] * WI + Im_[ Q ] * WR;

                    Re_[ Q ] := Re_[ P ] - TR;
                    Im_[ Q ] := Im_[ P ] - TI;
                    Re_[ P ] := Re_[ P ] + TR;
                    Im_[ P ] := Im_[ P ] + TI;
               end;

               Inc( I0, L );
          end;

          L := L * 2;
     end;
end;

//------------------------------------------------------------------------------

// 範囲をコア数で分割して並列実行（イテレーション毎のタスク生成を避ける）
procedure TSHTransform.ParFor( const N_:Integer; const Proc_:TProc<Integer> );
var
   I, W, C, A, B, T :Integer;
   Tasks :TArray<ITask>;
begin
     if ( not _IsPar ) or ( N_ < 8 ) then
     begin
          for I := 0 to N_-1 do Proc_( I );

          Exit;
     end;

     W := Min( TThread.ProcessorCount, N_ );
     C := ( N_ + W - 1 ) div W;

     SetLength( Tasks, W );

     T := 0;
     A := 0;
     while A < N_ do
     begin
          B := Min( N_-1, A + C - 1 );

          Tasks[ T ] := TTask.Run( MakeRangeWorker( A, B, Proc_ ) );

          Inc( T );  A := B + 1;
     end;

     SetLength( Tasks, T );

     TTask.WaitForAll( Tasks );
end;

//&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&& public

constructor TSHTransform.Create( const DegN_,LonN_,LatN_:Integer; const Loose_:Boolean = False );
begin
     inherited Create;

     Assert( LonN_ and ( LonN_ - 1 ) = 0, 'LonN must be a power of 2' );

     if Loose_ then
     begin
          Assert( LonN_ >= 2 * DegN_ + 2, 'LonN too small (sampling)' );
     end
     else
     begin
          Assert( LonN_ >= 3 * DegN_ + 1, 'LonN too small (aliasing)' );
          Assert( 2 * LatN_ >= 3 * DegN_ + 1, 'LatN too small (aliasing)' );
     end;

     _DegN := DegN_;
     _LonN := LonN_;
     _LatN := LatN_;

     _IsPar := _LatN * _DegN >= 2048;

     InitGauss;
     InitTable;
     InitFFT;

     SetLength( _W1, _LatN * _LonN );
     SetLength( _W2, _LatN * _LonN );
     SetLength( _W3, _LatN * _LonN );
     SetLength( _W4, _LatN * _LonN );
     SetLength( _W5, _LatN * _LonN );
     SetLength( _W6, _LatN * _LonN );

     SetLength( _FaR, _LatN * ( _DegN + 1 ) );
     SetLength( _FaI, _LatN * ( _DegN + 1 ) );
     SetLength( _FbR, _LatN * ( _DegN + 1 ) );
     SetLength( _FbI, _LatN * ( _DegN + 1 ) );

     SetLength( _AcR, ( _DegN + 1 ) * ( _DegN + 1 ) );
     SetLength( _AcI, ( _DegN + 1 ) * ( _DegN + 1 ) );
end;

destructor TSHTransform.Destroy;
begin

     inherited;
end;

//////////////////////////////////////////////////////////////////// M E T H O D

class procedure TSHTransform.FitGrid( const DegN_:Integer; out LonN_,LatN_:Integer );
begin
     LonN_ := 8;

     while LonN_ < 3 * DegN_ + 1 do LonN_ := LonN_ * 2;

     LatN_ := LonN_ div 2;
end;

//------------------------------------------------------------------------------

function TSHTransform.SpecIdx( const M_,N_:Integer ) :Integer;
begin
     Result := _MOfs[ M_ ] + ( N_ - M_ );
end;

//------------------------------------------------------------------------------

procedure TSHTransform.Synthesize( const C_:TArray<TDoubleC>; const G_:TArray<Double> );
begin
     ParFor( _LatN,
          procedure( J:Integer )
          var
             M, N, K, K0, I, X :Integer;
             SR, SI :Double;
          begin
               X := J * _LonN;

               for I := 0 to _LonN-1 do
               begin
                    _W1[ X + I ] := 0;
                    _W2[ X + I ] := 0;
               end;

               for M := 0 to _DegN do
               begin
                    K0 := _MOfs[ M ];
                    K  := J * _SpecN + K0;

                    SR := 0;  SI := 0;

                    for N := M to _DegN do
                    begin
                         SR := SR + C_[ K0 ].R * _Ps[ K ];
                         SI := SI + C_[ K0 ].I * _Ps[ K ];

                         Inc( K0 );  Inc( K );
                    end;

                    _W1[ X + M ] := SR;
                    _W2[ X + M ] := SI;
               end;

               _W2[ X ] := 0;

               for M := 1 to _DegN do
               begin
                    _W1[ X + _LonN - M ] := +_W1[ X + M ];
                    _W2[ X + _LonN - M ] := -_W2[ X + M ];
               end;

               RunFFT( _W1, _W2, X, True );

               for I := 0 to _LonN-1 do G_[ X + I ] := _W1[ X + I ];
          end );
end;

//------------------------------------------------------------------------------

procedure TSHTransform.SynthesizeGrad( const C_:TArray<TDoubleC>; const G_,Gt_,Gl_:TArray<Double> );
begin
     // 球面調和展開の解析微分：
     //   ∂G/∂θ = -(1/sinθ)・Σ C Hn^m e^{imλ}   （Hn^m = (1-μ²)dP~n^m/dμ）
     //   ∂G/∂λ =            Σ C im P~n^m e^{imλ}

     ParFor( _LatN,
          procedure( J:Integer )
          var
             M, N, K, K0, I, X :Integer;
             PR, PI, HR, HI, SI :Double;
          begin
               X := J * _LonN;

               SI := -1 / Sqrt( 1 - _Mus[ J ] * _Mus[ J ] );  // -1/sinθ

               for I := 0 to _LonN-1 do
               begin
                    _W1[ X + I ] := 0;  _W2[ X + I ] := 0;
                    _W3[ X + I ] := 0;  _W4[ X + I ] := 0;
                    _W5[ X + I ] := 0;  _W6[ X + I ] := 0;
               end;

               for M := 0 to _DegN do
               begin
                    K0 := _MOfs[ M ];
                    K  := J * _SpecN + K0;

                    PR := 0;  PI := 0;  // Σ C P~
                    HR := 0;  HI := 0;  // Σ C H

                    for N := M to _DegN do
                    begin
                         PR := PR + C_[ K0 ].R * _Ps[ K ];
                         PI := PI + C_[ K0 ].I * _Ps[ K ];
                         HR := HR + C_[ K0 ].R * _Hs[ K ];
                         HI := HI + C_[ K0 ].I * _Hs[ K ];

                         Inc( K0 );  Inc( K );
                    end;

                    _W1[ X + M ] := PR;
                    _W2[ X + M ] := PI;

                    _W3[ X + M ] := SI * HR;
                    _W4[ X + M ] := SI * HI;

                    _W5[ X + M ] := -M * PI;
                    _W6[ X + M ] := +M * PR;
               end;

               _W2[ X ] := 0;
               _W4[ X ] := 0;
               _W6[ X ] := 0;

               for M := 1 to _DegN do
               begin
                    _W1[ X + _LonN - M ] := +_W1[ X + M ];
                    _W2[ X + _LonN - M ] := -_W2[ X + M ];
                    _W3[ X + _LonN - M ] := +_W3[ X + M ];
                    _W4[ X + _LonN - M ] := -_W4[ X + M ];
                    _W5[ X + _LonN - M ] := +_W5[ X + M ];
                    _W6[ X + _LonN - M ] := -_W6[ X + M ];
               end;

               RunFFT( _W1, _W2, X, True );
               RunFFT( _W3, _W4, X, True );
               RunFFT( _W5, _W6, X, True );

               for I := 0 to _LonN-1 do
               begin
                    G_ [ X + I ] := _W1[ X + I ];
                    Gt_[ X + I ] := _W3[ X + I ];
                    Gl_[ X + I ] := _W5[ X + I ];
               end;
          end );
end;

//------------------------------------------------------------------------------

procedure TSHTransform.SynthesizeUV( const Psi_:TArray<TDoubleC>; const U_,V_:TArray<Double> );
begin
     ParFor( _LatN,
          procedure( J:Integer )
          var
             M, N, K, K0, I, X :Integer;
             PR, PI, HR, HI :Double;
          begin
               X := J * _LonN;

               for I := 0 to _LonN-1 do
               begin
                    _W1[ X + I ] := 0;  _W2[ X + I ] := 0;
                    _W3[ X + I ] := 0;  _W4[ X + I ] := 0;
               end;

               for M := 0 to _DegN do
               begin
                    K0 := _MOfs[ M ];
                    K  := J * _SpecN + K0;

                    PR := 0;  PI := 0;  // Σ Ψ P~
                    HR := 0;  HI := 0;  // Σ Ψ H

                    for N := M to _DegN do
                    begin
                         PR := PR + Psi_[ K0 ].R * _Ps[ K ];
                         PI := PI + Psi_[ K0 ].I * _Ps[ K ];
                         HR := HR + Psi_[ K0 ].R * _Hs[ K ];
                         HI := HI + Psi_[ K0 ].I * _Hs[ K ];

                         Inc( K0 );  Inc( K );
                    end;

                    // U = -(1-μ²)∂Ψ/∂μ  →  Um = -Σ Ψ H
                    _W1[ X + M ] := -HR;
                    _W2[ X + M ] := -HI;

                    // V = ∂Ψ/∂λ  →  Vm = im Σ Ψ P~
                    _W3[ X + M ] := -M * PI;
                    _W4[ X + M ] := +M * PR;
               end;

               _W2[ X ] := 0;
               _W4[ X ] := 0;

               for M := 1 to _DegN do
               begin
                    _W1[ X + _LonN - M ] := +_W1[ X + M ];
                    _W2[ X + _LonN - M ] := -_W2[ X + M ];
                    _W3[ X + _LonN - M ] := +_W3[ X + M ];
                    _W4[ X + _LonN - M ] := -_W4[ X + M ];
               end;

               RunFFT( _W1, _W2, X, True );
               RunFFT( _W3, _W4, X, True );

               for I := 0 to _LonN-1 do
               begin
                    U_[ X + I ] := _W1[ X + I ];
                    V_[ X + I ] := _W3[ X + I ];
               end;
          end );
end;

//------------------------------------------------------------------------------

procedure TSHTransform.Analyze( const G_:TArray<Double>; const C_:TArray<TDoubleC> );
begin
     ParFor( _LatN,
          procedure( J:Integer )
          var
             M, I, X :Integer;
          begin
               X := J * _LonN;

               for I := 0 to _LonN-1 do
               begin
                    _W1[ X + I ] := G_[ X + I ];
                    _W2[ X + I ] := 0;
               end;

               RunFFT( _W1, _W2, X, False );

               for M := 0 to _DegN do
               begin
                    _FaR[ J * ( _DegN + 1 ) + M ] := _W1[ X + M ] / _LonN;
                    _FaI[ J * ( _DegN + 1 ) + M ] := _W2[ X + M ] / _LonN;
               end;
          end );

     ParFor( _DegN+1,
          procedure( M:Integer )
          var
             J, N, K, K0, L, A :Integer;
             FR, FI, W :Double;
          begin
               L := _DegN - M + 1;
               A := M * ( _DegN + 1 );

               for N := 0 to L-1 do
               begin
                    _AcR[ A + N ] := 0;
                    _AcI[ A + N ] := 0;
               end;

               for J := 0 to _LatN-1 do
               begin
                    W := _Wes[ J ];

                    FR := _FaR[ J * ( _DegN + 1 ) + M ] * W;
                    FI := _FaI[ J * ( _DegN + 1 ) + M ] * W;

                    K := J * _SpecN + _MOfs[ M ];

                    for N := 0 to L-1 do
                    begin
                         _AcR[ A + N ] := _AcR[ A + N ] + FR * _Ps[ K ];
                         _AcI[ A + N ] := _AcI[ A + N ] + FI * _Ps[ K ];

                         Inc( K );
                    end;
               end;

               K0 := _MOfs[ M ];

               for N := 0 to L-1 do
               begin
                    C_[ K0 + N ].R := _AcR[ A + N ];
                    C_[ K0 + N ].I := _AcI[ A + N ];
               end;
          end );
end;

//------------------------------------------------------------------------------

procedure TSHTransform.AnalyzeFluxDiv( const A_,B_:TArray<Double>; const D_:TArray<TDoubleC> );
begin
     // Dn^m = Σj (wj/(1-μj²)) [ im Am(μj) P~n^m(μj) - Bm(μj) Hn^m(μj) ]
     //（∂B/∂μ の項は部分積分により微分を基底側へ移した厳密表現）

     ParFor( _LatN,
          procedure( J:Integer )
          var
             M, I, X :Integer;
             P :Double;
          begin
               X := J * _LonN;

               for I := 0 to _LonN-1 do
               begin
                    _W1[ X + I ] := A_[ X + I ];
                    _W2[ X + I ] := 0;
                    _W3[ X + I ] := B_[ X + I ];
                    _W4[ X + I ] := 0;
               end;

               RunFFT( _W1, _W2, X, False );
               RunFFT( _W3, _W4, X, False );

               P := _Wes[ J ] / ( ( 1 - _Mus[ J ] * _Mus[ J ] ) * _LonN );

               for M := 0 to _DegN do
               begin
                    _FaR[ J * ( _DegN + 1 ) + M ] := _W1[ X + M ] * P;
                    _FaI[ J * ( _DegN + 1 ) + M ] := _W2[ X + M ] * P;
                    _FbR[ J * ( _DegN + 1 ) + M ] := _W3[ X + M ] * P;
                    _FbI[ J * ( _DegN + 1 ) + M ] := _W4[ X + M ] * P;
               end;
          end );

     ParFor( _DegN+1,
          procedure( M:Integer )
          var
             J, N, K, K0, L, A :Integer;
             CR, CI, BR, BI :Double;
          begin
               L := _DegN - M + 1;
               A := M * ( _DegN + 1 );

               for N := 0 to L-1 do
               begin
                    _AcR[ A + N ] := 0;
                    _AcI[ A + N ] := 0;
               end;

               for J := 0 to _LatN-1 do
               begin
                    // im・Am
                    CR := -M * _FaI[ J * ( _DegN + 1 ) + M ];
                    CI := +M * _FaR[ J * ( _DegN + 1 ) + M ];

                    BR := _FbR[ J * ( _DegN + 1 ) + M ];
                    BI := _FbI[ J * ( _DegN + 1 ) + M ];

                    K := J * _SpecN + _MOfs[ M ];

                    for N := 0 to L-1 do
                    begin
                         _AcR[ A + N ] := _AcR[ A + N ] + CR * _Ps[ K ] - BR * _Hs[ K ];
                         _AcI[ A + N ] := _AcI[ A + N ] + CI * _Ps[ K ] - BI * _Hs[ K ];

                         Inc( K );
                    end;
               end;

               K0 := _MOfs[ M ];

               for N := 0 to L-1 do
               begin
                    D_[ K0 + N ].R := _AcR[ A + N ];
                    D_[ K0 + N ].I := _AcI[ A + N ];
               end;
          end );
end;

//$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 R O U T I N E 】

end. //######################################################################### ■
