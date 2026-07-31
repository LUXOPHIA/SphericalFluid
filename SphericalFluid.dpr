program SphericalFluid;

uses
  System.StartUpCopy,
  FMX.Forms,
  LUX in '_LIBRARY\LUXOPHIA\LUX\LUX.pas',
  LUX.D1 in '_LIBRARY\LUXOPHIA\LUX\LUX.D1.pas',
  LUX.D1.DIff in '_LIBRARY\LUXOPHIA\LUX\LUX.D1.DIff.pas',
  LUX.D1.Legendre in '_LIBRARY\LUXOPHIA\LUX\D1\Legendre\LUX.D1.Legendre.pas',
  LUX.D1.Legendre.DIff in '_LIBRARY\LUXOPHIA\LUX\D1\Legendre\LUX.D1.Legendre.DIff.pas',
  LUX.D2 in '_LIBRARY\LUXOPHIA\LUX\LUX.D2.pas',
  LUX.D2.Diff in '_LIBRARY\LUXOPHIA\LUX\LUX.D2.Diff.pas',
  LUX.D2x2 in '_LIBRARY\LUXOPHIA\LUX\LUX.D2x2.pas',
  LUX.D3 in '_LIBRARY\LUXOPHIA\LUX\LUX.D3.pas',
  LUX.D3.Diff in '_LIBRARY\LUXOPHIA\LUX\LUX.D3.Diff.pas',
  LUX.D3x3 in '_LIBRARY\LUXOPHIA\LUX\LUX.D3x3.pas',
  LUX.D4 in '_LIBRARY\LUXOPHIA\LUX\LUX.D4.pas',
  LUX.D4.Diff in '_LIBRARY\LUXOPHIA\LUX\LUX.D4.Diff.pas',
  LUX.D4x4 in '_LIBRARY\LUXOPHIA\LUX\LUX.D4x4.pas',
  LUX.D4x4.Diff in '_LIBRARY\LUXOPHIA\LUX\LUX.D4x4.Diff.pas',
  LUX.Complex in '_LIBRARY\LUXOPHIA\LUX\Complex\LUX.Complex.pas',
  LUX.Complex.Diff in '_LIBRARY\LUXOPHIA\LUX\Complex\LUX.Complex.Diff.pas',
  LUX.Color in '_LIBRARY\LUXOPHIA\LUX\Color\LUX.Color.pas',
  LUX.FMX.Graphics.D3 in '_LIBRARY\LUXOPHIA\LUX.FMX.Graphics.D3\LUX.FMX.Graphics.D3.pas',
  LUX.FMX.Graphics.D3.Shaper in '_LIBRARY\LUXOPHIA\LUX.FMX.Graphics.D3\LUX.FMX.Graphics.D3.Shaper.pas',
  LUX.Sphere.FMX in '_LIBRARY\LUXOPHIA\LUX.Sphere\FMX\LUX.Sphere.FMX.pas',
  LUX.ALFs in '_LIBRARY\LUXOPHIA\LUX.SphericalHarmonics\ALFs\LUX.ALFs.pas',
  LUX.NALFs in '_LIBRARY\LUXOPHIA\LUX.SphericalHarmonics\NALFs\LUX.NALFs.pas',
  LUX.NALFs.Term4 in '_LIBRARY\LUXOPHIA\LUX.SphericalHarmonics\NALFs\LUX.NALFs.Term4.pas',
  LUX.SH.Transform in '_LIBRARY\LUXOPHIA\LUX.SH.Transform.pas',
  LUX.SH.Fluid in '_LIBRARY\LUXOPHIA\LUX.SH.Fluid.pas',
  FluidSphere in 'FluidSphere.pas',
  Main in 'Main.pas' {FormMain};

{$R *.res}

begin
  Application.Initialize;
  Application.CreateForm(TFormMain, FormMain);
  Application.Run;
end.
