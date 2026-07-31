unit FluidSphere;

// 渦度場を球面ポリゴンとして表示するシェイプ
// ・渦度を頂点半径の起伏（山＝正、谷＝負）として表現
// ・色は１次元パレットテクスチャ（青＝谷 → 白＝零 → 赤＝山）を
//   テクスチャ座標経由で頂点ごとに参照する
// ・法線は球面調和展開の解析微分（∂ζ/∂θ, ∂ζ/∂λ）から厳密に計算する：
//     曲面 P(θ,λ) = f r^,  f = R(1 + a・tanh(ζ/s))
//     N ∝ f r^ - (∂f/∂θ) θ^ - (1/sinθ)(∂f/∂λ) λ^

interface //#################################################################### ■

uses System.SysUtils, System.Classes, System.Types, System.UITypes, System.RTLConsts,
     System.Math, System.Math.Vectors,
     FMX.Types3D, FMX.Controls3D, FMX.MaterialSources, FMX.Graphics,
     LUX,
     LUX.FMX.Graphics.D3;

type //$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 T Y P E 】

     //%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%% TFluidSphere3D

     TFluidSphere3D = class( TF3DShaper )
     private
       ///// M E T H O D
       function XYtoI( const X_,Y_:Integer ) :Integer; inline;
       procedure BuildPalette;
     protected
       _Polygons :TMeshData;
       _Material :TLightMaterialSource;
       _LonN     :Integer;               // 表示格子
       _LatN     :Integer;
       _SinT     :TArray<Double>;        // 各行の sinθ
       _CosT     :TArray<Double>;        // 各行の cosθ
       _SinL     :TArray<Double>;        // 各列の sinλ
       _CosL     :TArray<Double>;        // 各列の cosλ
       _Vals     :TArray<Double>;        // 渦度 ζ
       _ValT     :TArray<Double>;        // ∂ζ/∂θ
       _ValL     :TArray<Double>;        // ∂ζ/∂λ
       _Scale    :Double;
       _Radius   :Single;
       _Amp      :Single;
       ///// A C C E S S O R
       procedure SetRadius( const Radius_:Single );
       procedure SetAmp( const Amp_:Single );
       ///// M E T H O D
       procedure Render; override;
       procedure MakeGeometry; override;
       procedure MakeTopology; override;
     public
       constructor Create( Owner_:TComponent ); override;
       destructor Destroy; override;
       ///// P R O P E R T Y
       property Material :TLightMaterialSource read _Material               ;
       property Radius   :Single               read _Radius  write SetRadius;
       property Amp      :Single               read _Amp     write SetAmp   ;
       ///// M E T H O D
       procedure SetGrid( const LonN_,LatN_:Integer; const Mus_:TArray<Double> );
       procedure SetField( const G_,Gt_,Gl_:TArray<Double>; const Scale_:Double );
     end;

//$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 R O U T I N E 】

implementation //############################################################### ■

const
     PAL_W = 512;
     AMP_K = 0.35;   // 起伏倍率の基準（半径比）

//$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 C L A S S 】

//%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%% TFluidSphere3D

//&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&& private

function TFluidSphere3D.XYtoI( const X_,Y_:Integer ) :Integer;
begin
     Result := ( _LonN + 1 ) * Y_ + X_;
end;

//------------------------------------------------------------------------------

// 青（谷）→ 白（零）→ 赤（山）のグラデーション
procedure TFluidSphere3D.BuildPalette;
var
   B :TBitmap;
   D :TBitmapData;
   X, Y :Integer;
   T, R, G, BL :Single;
   C :TAlphaColor;
begin
     B := TBitmap.Create( PAL_W, 4 );
     try
        if B.Map( TMapAccess.Write, D ) then
        begin
             try
                for X := 0 to PAL_W-1 do
                begin
                     T := 2 * X / ( PAL_W - 1 ) - 1;

                     if T < 0 then
                     begin
                          // 白 → 青
                          R  := 1 + ( 0.08 - 1 ) * ( -T );
                          G  := 1 + ( 0.32 - 1 ) * ( -T );
                          BL := 1 + ( 0.90 - 1 ) * ( -T );
                     end
                     else
                     begin
                          // 白 → 赤
                          R  := 1 + ( 0.90 - 1 ) * T;
                          G  := 1 + ( 0.12 - 1 ) * T;
                          BL := 1 + ( 0.08 - 1 ) * T;
                     end;

                     C := TAlphaColorF.Create( R, G, BL, 1 ).ToAlphaColor;

                     for Y := 0 to 3 do D.SetPixel( X, Y, C );
                end;
             finally
                B.Unmap( D );
             end;
        end;

        _Material.Texture := B;
     finally
        B.Free;
     end;
end;

//&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&& protected

//////////////////////////////////////////////////////////////// A C C E S S O R

procedure TFluidSphere3D.SetRadius( const Radius_:Single );
begin
     _Radius := Radius_;

     upGeometry := True;

     Repaint;
end;

procedure TFluidSphere3D.SetAmp( const Amp_:Single );
begin
     _Amp := Amp_;

     upGeometry := True;

     Repaint;
end;

//////////////////////////////////////////////////////////////////// M E T H O D

procedure TFluidSphere3D.Render;
begin
     inherited;

     _Polygons.Render( Context, TMaterialSource.ValidMaterial( _Material ), AbsoluteOpacity );
end;

//------------------------------------------------------------------------------

procedure TFluidSphere3D.MakeGeometry;
var
   X, Y, I, K, W, H :Integer;
   T, S, F, DF, FT, FL, SN, CS, CL, SL, UE, U, VN, VS, A, NX, NY, NZ, NL :Double;
   P, N :TPoint3D;
begin
     if ( _LonN = 0 ) or ( Length( _Vals ) = 0 ) then
     begin
          _Polygons.VertexBuffer.Length := 0;

          Exit;
     end;

     W := _LonN + 1;
     H := _LatN + 2;

     // 極の値＝隣接行の平均
     VN := 0;
     VS := 0;
     for X := 0 to _LonN-1 do
     begin
          VN := VN + _Vals[ X ];
          VS := VS + _Vals[ ( _LatN - 1 ) * _LonN + X ];
     end;
     VN := VN / _LonN;
     VS := VS / _LonN;

     A := AMP_K * _Amp;

     with _Polygons.VertexBuffer do
     begin
          Length := W * H;

          UE := 1 - 2 / PAL_W;

          for Y := 0 to H-1 do
          begin
               if      Y = 0   then begin SN := 0;  CS := +1; end
               else if Y = H-1 then begin SN := 0;  CS := -1; end
                               else begin SN := _SinT[ Y-1 ];  CS := _CosT[ Y-1 ]; end;

               for X := 0 to W-1 do
               begin
                    if ( Y = 0 ) or ( Y = H-1 ) then
                    begin
                         if Y = 0 then T := VN
                                  else T := VS;

                         S := Tanh( T / _Scale );

                         F := _Radius * ( 1 + A * S );

                         if Y = 0 then N := TPoint3D.Create( 0, +1, 0 )
                                  else N := TPoint3D.Create( 0, -1, 0 );

                         P.Y := F * CS;
                         P.X := 0;
                         P.Z := 0;
                    end
                    else
                    begin
                         K := ( Y - 1 ) * _LonN + ( X mod _LonN );

                         T := _Vals[ K ] / _Scale;

                         S := Tanh( T );

                         // f = R(1 + a tanh(ζ/s)),  df/dζ = R a (1-tanh²)/s
                         F  := _Radius * ( 1 + A * S );
                         DF := _Radius * A * ( 1 - S * S ) / _Scale;

                         FT := DF * _ValT[ K ];   // ∂f/∂θ
                         FL := DF * _ValL[ K ];   // ∂f/∂λ

                         CL := _CosL[ X ];
                         SL := _SinL[ X ];

                         // r^ = ( sinθ cosλ, cosθ, -sinθ sinλ )
                         // θ^ = ( cosθ cosλ, -sinθ, -cosθ sinλ )
                         // λ^ = ( -sinλ, 0, -cosλ )
                         P.X := +F * SN * CL;
                         P.Y :=  F * CS;
                         P.Z := -F * SN * SL;

                         // N ∝ f r^ - (∂f/∂θ) θ^ - (∂f/∂λ / sinθ) λ^
                         NX := F * SN * CL - FT * CS * CL + FL / SN * SL;
                         NY := F * CS      + FT * SN;
                         NZ := -F * SN * SL + FT * CS * SL + FL / SN * CL;

                         NL := Sqrt( NX * NX + NY * NY + NZ * NZ );

                         N := TPoint3D.Create( NX / NL, NY / NL, NZ / NL );
                    end;

                    U := ( S + 1 ) / 2 * UE + 1 / PAL_W;

                    I := XYtoI( X, Y );

                    Vertices [ I ] := P;
                    Normals  [ I ] := N;
                    TexCoord0[ I ] := TPointF.Create( U, 0.5 );
               end;
          end;
     end;
end;

//------------------------------------------------------------------------------

procedure TFluidSphere3D.MakeTopology;
var
   X, Y, I :Integer;
begin
     with _Polygons.IndexBuffer do
     begin
          if _LonN = 0 then
          begin
               Length := 0;

               Exit;
          end;

          Length := 3{Poin} * 2{Face} * _LonN * ( _LatN + 1 );

          I := 0;
          for Y := 0 to _LatN do
          begin
               for X := 0 to _LonN-1 do
               begin
                    Indices[ I ] := XYtoI( X  , Y   );  Inc( I );
                    Indices[ I ] := XYtoI( X+1, Y   );  Inc( I );
                    Indices[ I ] := XYtoI( X+1, Y+1 );  Inc( I );

                    Indices[ I ] := XYtoI( X+1, Y+1 );  Inc( I );
                    Indices[ I ] := XYtoI( X  , Y+1 );  Inc( I );
                    Indices[ I ] := XYtoI( X  , Y   );  Inc( I );
               end;
          end;
     end;
end;

//&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&&& public

constructor TFluidSphere3D.Create( Owner_:TComponent );
begin
     inherited;

     _Polygons := TMeshData.Create;

     _Material := TLightMaterialSource.Create( Self );
     _Material.Ambient  := $FF202028;
     _Material.Diffuse  := TAlphaColors.White;
     _Material.Specular := TAlphaColors.Null;

     BuildPalette;

     _LonN   := 0;
     _LatN   := 0;
     _Scale  := 1;
     _Radius := 4;
     _Amp    := 0.7;
end;

destructor TFluidSphere3D.Destroy;
begin
     _Polygons.Free;

     inherited;
end;

//////////////////////////////////////////////////////////////////// M E T H O D

procedure TFluidSphere3D.SetGrid( const LonN_,LatN_:Integer; const Mus_:TArray<Double> );
var
   Y :Integer;
begin
     Assert( ( LonN_ + 1 ) * ( LatN_ + 2 ) < 65536, 'display mesh exceeds 16bit index range' );

     _LonN := LonN_;
     _LatN := LatN_;

     SetLength( _SinT, _LatN );
     SetLength( _CosT, _LatN );

     for Y := 0 to _LatN-1 do
     begin
          _CosT[ Y ] := Mus_[ Y ];
          _SinT[ Y ] := Sqrt( 1 - Mus_[ Y ] * Mus_[ Y ] );
     end;

     SetLength( _SinL, _LonN+1 );
     SetLength( _CosL, _LonN+1 );

     for Y := 0 to _LonN do
     begin
          _CosL[ Y ] := Cos( Pi2 * Y / _LonN );
          _SinL[ Y ] := Sin( Pi2 * Y / _LonN );
     end;

     _Vals := nil;
     _ValT := nil;
     _ValL := nil;

     upGeometry := True;
     upTopology := True;

     Repaint;
end;

//------------------------------------------------------------------------------

procedure TFluidSphere3D.SetField( const G_,Gt_,Gl_:TArray<Double>; const Scale_:Double );
begin
     _Vals := G_;
     _ValT := Gt_;
     _ValL := Gl_;

     if Scale_ > 0 then _Scale := Scale_;

     upGeometry := True;

     Repaint;
end;

//$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$$【 R O U T I N E 】

end. //######################################################################### ■
