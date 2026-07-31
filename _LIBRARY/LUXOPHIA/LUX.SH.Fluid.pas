unit LUX.SH.Fluid;

// 球面上の順圧渦度方程式（非発散２次元流体）のスペクトル法ソルバ
//
//   ∂ζ/∂t = -∇・( v (ζ + f) ),   f = 2Ω μ,   ∇²Ψ = ζ,   v = k×∇Ψ
//
// ・逆ラプラシアンはスペクトル空間で厳密（Ψn^m = -ζn^m / n(n+1)）。
// ・非線形項は変換法（フラックス形式＋部分積分）で評価し、
//   無エイリアス格子によりエネルギーとエンストロフィーが保存される。
//   粘性項を一切含まないため数値拡散は生じない。
// ・時間積分は古典的 Runge-Kutta ４次。

interface //#################################################################### ■

uses System.Math,
     LUX,
     LUX.Complex,
     LUX.SH.Transform;

type //$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 T Y P E 】

     //$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 C L A S S 】

     //%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%% TSHFluid

     TSHFluid = class
     private
     protected
       _Trans :TSHTransform;
       _Zeta  :TArray<TDoubleC>;          // 渦度（スペクトル・プログノスティック変数）
       _Psi   :TArray<TDoubleC>;
       _K1, _K2, _K3, _K4, _Zt :TArray<TDoubleC>;
       _Gz, _Gu, _Gv, _Ga, _Gb :TArray<Double>;
       _Omega     :Double;                // 自転角速度
       _VMax      :Double;                // 直近の最大風速（CFL 用）
       _Time      :Double;
       _HyperOn   :Boolean;               // 高次スペクトルフィルタ（既定：オフ）
       _ZetaScale :Double;                // 表示用スケール（初期の最大渦度）
       ///// M E T H O D
       procedure Tendency( const Z_,T_:TArray<TDoubleC> );
     public
       constructor Create( const DegN_:Integer );
       destructor Destroy; override;
       ///// P R O P E R T Y
       property Trans     :TSHTransform     read _Trans                ;
       property Zeta      :TArray<TDoubleC> read _Zeta                 ;
       property Omega     :Double       read _Omega     write _Omega   ;
       property VMax      :Double       read _VMax                     ;
       property Time      :Double       read _Time                     ;
       property HyperOn   :Boolean      read _HyperOn   write _HyperOn ;
       property ZetaScale :Double       read _ZetaScale                ;
       ///// M E T H O D
       procedure InitRandom( const Seed_:Integer );
       function SuggestDt( const CFL_:Double ) :Double;
       procedure Step( const dT_:Double );
       procedure GetZetaGrid( const G_:TArray<Double> );
       function Energy :Double;
       function Enstrophy :Double;
     end;

//$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 R O U T I N E 】

implementation //############################################################### ■

//$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 C L A S S 】

//%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%% TSHFluid

//&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&& protected

//////////////////////////////////////////////////////////////////// M E T H O D

procedure TSHFluid.Tendency( const Z_,T_:TArray<TDoubleC> );
var
   M, N, K, J, I, X :Integer;
   F2, S2, ZA, U, V, V2, VM :Double;
begin
     with _Trans do
     begin
          ///// Ψ = ∇⁻² ζ
          for M := 0 to DegN do
          begin
               for N := M to DegN do
               begin
                    K := SpecIdx( M, N );

                    if N = 0 then
                    begin
                         _Psi[ K ].R := 0;
                         _Psi[ K ].I := 0;
                    end
                    else
                    begin
                         _Psi[ K ].R := -Z_[ K ].R / ( 1.0 * N * ( N + 1 ) );
                         _Psi[ K ].I := -Z_[ K ].I / ( 1.0 * N * ( N + 1 ) );
                    end;
               end;
          end;

          ///// 格子空間へ
          Synthesize( Z_, _Gz );
          SynthesizeUV( _Psi, _Gu, _Gv );

          ///// フラックス A = U(ζ+f), B = V(ζ+f)
          VM := 0;

          for J := 0 to LatN-1 do
          begin
               F2 := 2 * _Omega * Mus[ J ];
               S2 := 1 / ( 1 - Mus[ J ] * Mus[ J ] );

               X := J * LonN;

               for I := 0 to LonN-1 do
               begin
                    ZA := _Gz[ X + I ] + F2;

                    U := _Gu[ X + I ];
                    V := _Gv[ X + I ];

                    _Ga[ X + I ] := U * ZA;
                    _Gb[ X + I ] := V * ZA;

                    V2 := ( U * U + V * V ) * S2;

                    if V2 > VM then VM := V2;
               end;
          end;

          _VMax := Sqrt( VM );

          ///// ∂ζ/∂t = -∇・( v ζa )
          AnalyzeFluxDiv( _Ga, _Gb, T_ );

          for K := 0 to SpecN-1 do
          begin
               T_[ K ].R := -T_[ K ].R;
               T_[ K ].I := -T_[ K ].I;
          end;
     end;
end;

//&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&& public

constructor TSHFluid.Create( const DegN_:Integer );
var
   LonN, LatN :Integer;
begin
     inherited Create;

     TSHTransform.FitGrid( DegN_, LonN, LatN );

     _Trans := TSHTransform.Create( DegN_, LonN, LatN );

     SetLength( _Zeta, _Trans.SpecN );
     SetLength( _Psi , _Trans.SpecN );
     SetLength( _K1  , _Trans.SpecN );
     SetLength( _K2  , _Trans.SpecN );
     SetLength( _K3  , _Trans.SpecN );
     SetLength( _K4  , _Trans.SpecN );
     SetLength( _Zt  , _Trans.SpecN );

     SetLength( _Gz, LatN * LonN );
     SetLength( _Gu, LatN * LonN );
     SetLength( _Gv, LatN * LonN );
     SetLength( _Ga, LatN * LonN );
     SetLength( _Gb, LatN * LonN );

     _Omega     := 0;
     _Time      := 0;
     _HyperOn   := False;
     _ZetaScale := 1;
end;

destructor TSHFluid.Destroy;
begin
     _Trans.Free;

     inherited;
end;

//////////////////////////////////////////////////////////////////// M E T H O D

// 大規模スケール（3 ≤ n ≤ 8）にランダムな渦度を与え、RMS 風速 = 1 に正規化する
procedure TSHFluid.InitRandom( const Seed_:Integer );
var
   M, N, K, I :Integer;
   E, S :Double;
begin
     RandSeed := Seed_;

     for K := 0 to _Trans.SpecN-1 do
     begin
          _Zeta[ K ].R := 0;
          _Zeta[ K ].I := 0;
     end;

     for N := 3 to Min( 8, _Trans.DegN ) do
     begin
          for M := 0 to N do
          begin
               K := _Trans.SpecIdx( M, N );

               _Zeta[ K ].R := RandG( 0, 1 );

               if M > 0 then _Zeta[ K ].I := RandG( 0, 1 );
          end;
     end;

     // RMS 風速 = √( 2E / 4π ) を 1 に正規化
     E := Energy;

     S := 1 / Sqrt( E / Pi2 );

     for K := 0 to _Trans.SpecN-1 do
     begin
          _Zeta[ K ].R := _Zeta[ K ].R * S;
          _Zeta[ K ].I := _Zeta[ K ].I * S;
     end;

     _Time := 0;

     // 表示スケール＝初期の最大渦度、CFL 用に VMax も初期化
     GetZetaGrid( _Gz );

     S := 0;
     for I := 0 to Length( _Gz )-1 do
          if Abs( _Gz[ I ] ) > S then S := Abs( _Gz[ I ] );

     _ZetaScale := S;

     Tendency( _Zeta, _K1 );
end;

//------------------------------------------------------------------------------

function TSHFluid.SuggestDt( const CFL_:Double ) :Double;
begin
     Result := CFL_ / ( _Trans.DegN * Max( _VMax, 0.1 ) );
end;

//------------------------------------------------------------------------------

procedure TSHFluid.Step( const dT_:Double );
var
   K, M, N :Integer;
   H, F, R :Double;
begin
     H := dT_ / 2;

     Tendency( _Zeta, _K1 );

     for K := 0 to _Trans.SpecN-1 do
     begin
          _Zt[ K ].R := _Zeta[ K ].R + H * _K1[ K ].R;
          _Zt[ K ].I := _Zeta[ K ].I + H * _K1[ K ].I;
     end;

     Tendency( _Zt, _K2 );

     for K := 0 to _Trans.SpecN-1 do
     begin
          _Zt[ K ].R := _Zeta[ K ].R + H * _K2[ K ].R;
          _Zt[ K ].I := _Zeta[ K ].I + H * _K2[ K ].I;
     end;

     Tendency( _Zt, _K3 );

     for K := 0 to _Trans.SpecN-1 do
     begin
          _Zt[ K ].R := _Zeta[ K ].R + dT_ * _K3[ K ].R;
          _Zt[ K ].I := _Zeta[ K ].I + dT_ * _K3[ K ].I;
     end;

     Tendency( _Zt, _K4 );

     H := dT_ / 6;

     for K := 0 to _Trans.SpecN-1 do
     begin
          _Zeta[ K ].R := _Zeta[ K ].R + H * ( _K1[ K ].R + 2 * ( _K2[ K ].R + _K3[ K ].R ) + _K4[ K ].R );
          _Zeta[ K ].I := _Zeta[ K ].I + H * ( _K1[ K ].I + 2 * ( _K2[ K ].I + _K3[ K ].I ) + _K4[ K ].I );
     end;

     ///// 任意の高次スペクトルフィルタ（既定はオフ＝完全無拡散）
     if _HyperOn then
     begin
          with _Trans do
          begin
               R := 1.0 * DegN * ( DegN + 1 );

               for M := 0 to DegN do
               begin
                    for N := M to DegN do
                    begin
                         K := SpecIdx( M, N );

                         F := Exp( -dT_ * 50 * IntPower( N * ( N + 1 ) / R, 8 ) );

                         _Zeta[ K ].R := _Zeta[ K ].R * F;
                         _Zeta[ K ].I := _Zeta[ K ].I * F;
                    end;
               end;
          end;
     end;

     _Time := _Time + dT_;
end;

//------------------------------------------------------------------------------

procedure TSHFluid.GetZetaGrid( const G_:TArray<Double> );
begin
     _Trans.Synthesize( _Zeta, G_ );
end;

//------------------------------------------------------------------------------

// 運動エネルギー E = (1/2)∫|∇Ψ|² dS = π Σ mult |ζn^m|² / n(n+1)
function TSHFluid.Energy :Double;
var
   M, N, K :Integer;
   E :Double;
begin
     Result := 0;

     for M := 0 to _Trans.DegN do
     begin
          for N := Max( M, 1 ) to _Trans.DegN do
          begin
               K := _Trans.SpecIdx( M, N );

               E := ( _Zeta[ K ].R * _Zeta[ K ].R + _Zeta[ K ].I * _Zeta[ K ].I ) / ( 1.0 * N * ( N + 1 ) );

               if M > 0 then E := E * 2;

               Result := Result + E;
          end;
     end;

     Result := Result * Pi;
end;

//------------------------------------------------------------------------------

// エンストロフィー Z = (1/2)∫ζ² dS = π Σ mult |ζn^m|²
function TSHFluid.Enstrophy :Double;
var
   M, N, K :Integer;
   E :Double;
begin
     Result := 0;

     for M := 0 to _Trans.DegN do
     begin
          for N := M to _Trans.DegN do
          begin
               K := _Trans.SpecIdx( M, N );

               E := _Zeta[ K ].R * _Zeta[ K ].R + _Zeta[ K ].I * _Zeta[ K ].I;

               if M > 0 then E := E * 2;

               Result := Result + E;
          end;
     end;

     Result := Result * Pi;
end;

//$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 R O U T I N E 】

end. //######################################################################### ■
