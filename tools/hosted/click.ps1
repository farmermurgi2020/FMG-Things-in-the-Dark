# RM-33: one left click for the game's "click to start". Only ever aimed at the window of the process id it is given.
# Default: a click message straight to that window, the owner's mouse isn't touched. -Real: a true click, and only if that window is in front.
param([Parameter(Mandatory)][int]$ProcessId, [switch]$Real)
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class W {
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Ri, B; }
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, IntPtr e);
}
'@
$h = (Get-Process -Id $ProcessId -ErrorAction Stop).MainWindowHandle
if ($h -eq [IntPtr]::Zero) { 'no window yet'; exit 1 }
if (-not $Real) {
  $p = [IntPtr]((300 -shl 16) -bor 400)
  [void][W]::PostMessage($h, 0x201, [IntPtr]1, $p); Start-Sleep -Milliseconds 400; [void][W]::PostMessage($h, 0x202, [IntPtr]0, $p)
  'click message sent'; exit 0
}
[void][W]::SetForegroundWindow($h); Start-Sleep -Milliseconds 300
if ([W]::GetForegroundWindow() -ne $h) { 'the game is not in front: no click'; exit 1 }
$r = New-Object W+R; [void][W]::GetWindowRect($h, [ref]$r)
[void][W]::SetCursorPos([int](($r.L + $r.Ri) / 2), [int](($r.T + $r.B) / 2))
[W]::mouse_event(2, 0, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 300; [W]::mouse_event(4, 0, 0, 0, [IntPtr]::Zero)
'real click sent'
