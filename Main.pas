unit Main;

interface //#################################################################### ■

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Variants,
  System.Math, System.Diagnostics,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs, FMX.StdCtrls,
  FMX.ListBox, FMX.Viewport3D, FMX.Controls.Presentation, FMX.Objects,
  LUX,
  LUX.D4x4,
  LUX.Complex,
  LUX.FMX.Graphics.D3,
  LUX.Sphere.FMX,
  LUX.SH.Transform,
  LUX.SH.Fluid,
  FluidSphere;

type
  TFormMain = class(TForm)
    Viewport3D1: TViewport3D;
    PanelR: TPanel;
      LabelReso: TLabel;
        ComboBoxReso: TComboBox;
      ButtonReset: TButton;
      LabelOmega: TLabel;
        TrackBarOmega: TTrackBar;
      LabelAmp: TLabel;
        TrackBarAmp: TTrackBar;
      LabelSpeed: TLabel;
        TrackBarSpeed: TTrackBar;
      CheckBoxHyper: TCheckBox;
      LabelInfo: TLabel;
    Timer1: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure Timer1Timer(Sender: TObject);
    procedure ComboBoxResoChange(Sender: TObject);
    procedure ButtonResetClick(Sender: TObject);
    procedure TrackBarOmegaChange(Sender: TObject);
    procedure TrackBarAmpChange(Sender: TObject);
    procedure CheckBoxHyperChange(Sender: TObject);
    procedure Viewport3D1MouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure Viewport3D1MouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
    procedure Viewport3D1MouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
  private
    { private 宣言 }
    _MouseS :TShiftState;
    _MouseP :TPointF;
    _Busy   :Boolean;
    _Watch  :TStopwatch;
    _LastT  :Double;
    _FPS    :Double;
    _E0     :Double;
    _Z0     :Double;
    _Seed   :Integer;
    procedure Rebuild;
    procedure Restart;
    procedure UpdateView;
  public
    { public 宣言 }
    _World3D  :TWorld3D;
    _Camera3D :TCamera3D;
    _Light3D1 :TLight3D;
    _Light3D2 :TLight3D;
    _Light3D3 :TLight3D;
    _Sphere3D :TFluidSphere3D;
    _Fluid    :TSHFluid;
    ///// 表示用（表示メッシュは常に 256×128：スペクトル合成による帯域制限補間）
    _Disp     :TSHTransform;
    _DispN    :Integer;
    _CDisp    :TArray<TDoubleC>;
    _Grid     :TArray<Double>;
    _GridT    :TArray<Double>;
    _GridL    :TArray<Double>;
  end;

const
     DISP_LON = 256;
     DISP_LAT = 128;

var
  FormMain: TFormMain;

implementation //############################################################### ■

{$R *.fmx}

//------------------------------------------------------------------------------

procedure TFormMain.FormCreate(Sender: TObject);
var
   M :TSingleM4;
begin
     Caption := 'Spherical Fluid';

     ///// ３Ｄシーン

     _World3D := TWorld3D.Create( Viewport3D1 );

     _Camera3D := TCamera3D.Create( _World3D );
     _Camera3D.AngleX := DegToRad( 20 );
     _Camera3D.AngleY := DegToRad( 25 );

     Viewport3D1.Camera := _Camera3D.Camera;
     Viewport3D1.Color  := $FF0B0E14;

     // ライトはワールドに固定（カメラを回すと球の見える面が変わる）
     _Light3D1 := TLight3D.Create( _World3D );
     _Light3D2 := TLight3D.Create( _World3D );
     _Light3D3 := TLight3D.Create( _World3D );

     _Light3D1.Color := TAlphaColorF.Create( 0.85, 0.85, 0.85 ).ToAlphaColor;
     _Light3D2.Color := TAlphaColorF.Create( 0.30, 0.30, 0.35 ).ToAlphaColor;
     _Light3D3.Color := TAlphaColorF.Create( 0.30, 0.30, 0.35 ).ToAlphaColor;

     M := TSingleM4.RotateX( ArcTan( 1/Sqrt(2) ) );
     _Light3D1.Pose := M * TSingleM4.RotateX( DegToRad( +90 ) );
     _Light3D2.Pose := M * TSingleM4.RotateY( DegToRad( -135 ) );
     _Light3D3.Pose := M * TSingleM4.RotateY( DegToRad( +135 ) );

     _Sphere3D := TFluidSphere3D.Create( _World3D );

     ///// ＵＩ

     LabelReso  .Text := 'Resolution ( truncation / grid )';
     ButtonReset.Text := 'Reset ( random vorticity )';
     LabelOmega .Text := 'Rotation Rate';
     LabelAmp   .Text := 'Relief Amplitude';
     LabelSpeed .Text := 'Time Scale';
     CheckBoxHyper.Text := 'Hyperviscosity ( off = no diffusion )';

     ComboBoxReso.Items.Add( 'T21  (  64 x  32 )' );
     ComboBoxReso.Items.Add( 'T42  ( 128 x  64 )' );
     ComboBoxReso.Items.Add( 'T85  ( 256 x 128 )' );
     ComboBoxReso.Items.Add( 'T170 ( 512 x 256 )' );

     _Seed := 20260723;

     _Watch := TStopwatch.StartNew;

     ComboBoxReso.ItemIndex := 2;  // T85（OnChange 経由で Rebuild）

     if _Fluid = nil then Rebuild;
end;

procedure TFormMain.FormDestroy(Sender: TObject);
begin
     Timer1.Enabled := False;

     _Fluid.Free;
     _Disp .Free;
end;

//------------------------------------------------------------------------------

procedure TFormMain.Rebuild;
const
     DEGS :array [ 0..3 ] of Integer = ( 21, 42, 85, 170 );
var
   N :Integer;
begin
     if _Busy then Exit;

     _Busy := True;
     try
        FreeAndNil( _Fluid );

        N := DEGS[ EnsureRange( ComboBoxReso.ItemIndex, 0, 3 ) ];

        _Fluid := TSHFluid.Create( N );

        _Fluid.Omega   := TrackBarOmega.Value;
        _Fluid.HyperOn := CheckBoxHyper.IsChecked;

        _Fluid.InitRandom( _Seed );

        _E0 := _Fluid.Energy;
        _Z0 := _Fluid.Enstrophy;

        ///// 表示用の合成器（表示メッシュのナイキスト次数まで）

        FreeAndNil( _Disp );

        _DispN := Min( N, DISP_LON div 2 - 1 );

        _Disp := TSHTransform.Create( _DispN, DISP_LON, DISP_LAT, True{Loose} );

        SetLength( _CDisp, _Disp.SpecN );
        SetLength( _Grid , DISP_LAT * DISP_LON );
        SetLength( _GridT, DISP_LAT * DISP_LON );
        SetLength( _GridL, DISP_LAT * DISP_LON );

        _Sphere3D.Amp := TrackBarAmp.Value;
        _Sphere3D.SetGrid( DISP_LON, DISP_LAT, _Disp.Mus );

        UpdateView;
     finally
        _Busy := False;
     end;
end;

procedure TFormMain.Restart;
begin
     if _Fluid = nil then Exit;

     Inc( _Seed, 1 );

     _Fluid.InitRandom( _Seed );

     _E0 := _Fluid.Energy;
     _Z0 := _Fluid.Enstrophy;

     UpdateView;
end;

//------------------------------------------------------------------------------

// 渦度と勾配（解析微分）を表示格子へ合成してメッシュを更新する
procedure TFormMain.UpdateView;
var
   M, N :Integer;
begin
     if ( _Fluid = nil ) or ( _Disp = nil ) then Exit;

     for M := 0 to _DispN do
     begin
          for N := M to _DispN do
               _CDisp[ _Disp.SpecIdx( M, N ) ] := _Fluid.Zeta[ _Fluid.Trans.SpecIdx( M, N ) ];
     end;

     _Disp.SynthesizeGrad( _CDisp, _Grid, _GridT, _GridL );

     _Sphere3D.SetField( _Grid, _GridT, _GridL, _Fluid.ZetaScale );
end;

//------------------------------------------------------------------------------

procedure TFormMain.Timer1Timer(Sender: TObject);
var
   T, dtR, Adv, dt, E, Z :Double;
   Steps :Integer;
begin
     if ( _Fluid = nil ) or _Busy then Exit;

     T     := _Watch.Elapsed.TotalSeconds;
     dtR   := EnsureRange( T - _LastT, 0, 0.1 );
     _LastT := T;

     if dtR > 0 then _FPS := 0.9 * _FPS + 0.1 / dtR;

     ///// 時間積分（CFL 条件を満たす刻み幅で必要数だけサブステップ）

     Adv   := TrackBarSpeed.Value * dtR;
     Steps := 0;

     while ( Adv > 1E-9 ) and ( Steps < 4 ) do
     begin
          dt := Min( Min( _Fluid.SuggestDt( 0.5 ), 0.01 ), Adv );

          _Fluid.Step( dt );

          Adv := Adv - dt;

          Inc( Steps );
     end;

     ///// 表示更新

     if Steps > 0 then UpdateView;

     E := _Fluid.Energy;
     Z := _Fluid.Enstrophy;

     LabelInfo.Text := Format(
            'FPS : %.0f'#13#10
          + 't = %.2f'#13#10
          + 'Max Wind Speed = %.2f'#13#10
          + #13#10
          + 'Relative Drift :'#13#10
          + '  Energy      %.1e'#13#10
          + '  Enstrophy   %.1e',
          [ _FPS, _Fluid.Time, _Fluid.VMax,
            ( E - _E0 ) / _E0, ( Z - _Z0 ) / _Z0 ] );
end;

//------------------------------------------------------------------------------

procedure TFormMain.ComboBoxResoChange(Sender: TObject);
begin
     if _Sphere3D <> nil then Rebuild;
end;

procedure TFormMain.ButtonResetClick(Sender: TObject);
begin
     Restart;
end;

procedure TFormMain.TrackBarOmegaChange(Sender: TObject);
begin
     if _Fluid <> nil then _Fluid.Omega := TrackBarOmega.Value;
end;

procedure TFormMain.TrackBarAmpChange(Sender: TObject);
begin
     if _Sphere3D <> nil then _Sphere3D.Amp := TrackBarAmp.Value;
end;

procedure TFormMain.CheckBoxHyperChange(Sender: TObject);
begin
     if _Fluid <> nil then _Fluid.HyperOn := CheckBoxHyper.IsChecked;
end;

//------------------------------------------------------------------------------

procedure TFormMain.Viewport3D1MouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
     _MouseS := Shift;
     _MouseP := TPointF.Create( X, Y );
end;

procedure TFormMain.Viewport3D1MouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
var
   P :TPointF;
begin
     if ssLeft in _MouseS then
     begin
          P := TPointF.Create( X, Y );

          with _Camera3D do
          begin
               AngleX := AngleX - DegToRad( P.X - _MouseP.X );
               AngleY := AngleY + DegToRad( P.Y - _MouseP.Y );
          end;

          _MouseP := P;
     end;
end;

procedure TFormMain.Viewport3D1MouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
     Viewport3D1MouseMove( Sender, Shift, X, Y );

     _MouseS := [];
end;

end. //######################################################################### ■
