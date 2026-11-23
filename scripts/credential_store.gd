class_name GladeCredentialStore
extends RefCounted

const TARGET := "Gnome World cloud inference"
const POWERSHELL := """
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$source = @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Runtime.InteropServices.ComTypes;
public static class GladeCredentialNative {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct CREDENTIAL {
        public UInt32 Flags, Type;
        public string TargetName, Comment;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
        public UInt32 CredentialBlobSize;
        public IntPtr CredentialBlob;
        public UInt32 Persist, AttributeCount;
        public IntPtr Attributes;
        public string TargetAlias, UserName;
    }
    [DllImport("Advapi32.dll", EntryPoint="CredWriteW", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool CredWrite(ref CREDENTIAL credential, UInt32 flags);
    [DllImport("Advapi32.dll", EntryPoint="CredReadW", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool CredRead(string target, UInt32 type, UInt32 flags, out IntPtr credential);
    [DllImport("Advapi32.dll", EntryPoint="CredDeleteW", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool CredDelete(string target, UInt32 type, UInt32 flags);
    [DllImport("Advapi32.dll")]
    static extern void CredFree(IntPtr buffer);
    public static void Store(string target, string secret) {
        byte[] bytes = Encoding.UTF8.GetBytes(secret);
        IntPtr blob = Marshal.AllocHGlobal(bytes.Length);
        try {
            Marshal.Copy(bytes, 0, blob, bytes.Length);
            CREDENTIAL c = new CREDENTIAL();
            c.Type = 1; c.TargetName = target; c.UserName = "OpenCode";
            c.CredentialBlob = blob; c.CredentialBlobSize = (UInt32)bytes.Length;
            c.Persist = 2;
            if (!CredWrite(ref c, 0)) throw new Exception("CredWrite error " + Marshal.GetLastWin32Error());
        } finally {
            Array.Clear(bytes, 0, bytes.Length);
            Marshal.Copy(bytes, 0, blob, bytes.Length);
            Marshal.FreeHGlobal(blob);
        }
    }
    public static string Load(string target) {
        IntPtr pointer;
        if (!CredRead(target, 1, 0, out pointer)) {
            int error = Marshal.GetLastWin32Error();
            if (error == 1168) return String.Empty;
            throw new Exception("CredRead error " + error);
        }
        try {
            CREDENTIAL c = (CREDENTIAL)Marshal.PtrToStructure(pointer, typeof(CREDENTIAL));
            byte[] bytes = new byte[c.CredentialBlobSize];
            Marshal.Copy(c.CredentialBlob, bytes, 0, bytes.Length);
            try { return Encoding.UTF8.GetString(bytes); }
            finally { Array.Clear(bytes, 0, bytes.Length); }
        } finally { CredFree(pointer); }
    }
    public static void Clear(string target) {
        if (!CredDelete(target, 1, 0)) {
            int error = Marshal.GetLastWin32Error();
            if (error != 1168) throw new Exception("CredDelete error " + error);
        }
    }
}
'@
try {
    Add-Type -TypeDefinition $source
    $target = [Environment]::GetEnvironmentVariable('GNOME_WORLD_CREDENTIAL_TARGET')
    {{ACTION}}
} catch { [Console]::Out.WriteLine('ERROR:' + $_.Exception.GetType().Name + ': ' + $_.Exception.Message); exit 0 }
"""

var last_error := ""

func is_supported() -> bool:
	return OS.get_name() == "Windows"

func load_key(target: String = TARGET) -> String:
	var result := _run("[Console]::Out.WriteLine('VALUE:' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes([GladeCredentialNative]::Load($target))))", target)
	if not result.begins_with("VALUE:"):
		if last_error.is_empty():
			last_error = "Could not read the Windows Credential Manager entry."
		return ""
	last_error = ""
	return Marshalls.base64_to_utf8(result.trim_prefix("VALUE:").strip_edges())

func store_key(secret: String, target: String = TARGET) -> bool:
	if secret.is_empty():
		return clear_key(target)
	var result := _run("[GladeCredentialNative]::Store($target, [Environment]::GetEnvironmentVariable('GNOME_WORLD_CREDENTIAL_SECRET')); [Console]::Out.WriteLine('OK')", target, secret)
	return _succeeded(result)

func clear_key(target: String = TARGET) -> bool:
	var result := _run("[GladeCredentialNative]::Clear($target); [Console]::Out.WriteLine('OK')", target)
	return _succeeded(result)

func _succeeded(result: String) -> bool:
	if result == "OK":
		last_error = ""
		return true
	if last_error.is_empty():
		last_error = "Could not update the Windows Credential Manager entry."
	return false

func _run(action: String, target: String, secret := "") -> String:
	if not is_supported():
		last_error = "Windows Credential Manager is only available on Windows."
		return "ERROR"
	last_error = ""
	var script := POWERSHELL.replace("{{ACTION}}", action)
	OS.set_environment("GNOME_WORLD_CREDENTIAL_TARGET", target)
	if not secret.is_empty():
		OS.set_environment("GNOME_WORLD_CREDENTIAL_SECRET", secret)
	var output: Array[String] = []
	var exit_code := OS.execute("powershell.exe", PackedStringArray([
		"-NoProfile", "-NonInteractive", "-OutputFormat", "Text", "-ExecutionPolicy", "Bypass", "-EncodedCommand",
		Marshalls.raw_to_base64(script.to_utf16_buffer())
	]), output, true, true)
	OS.unset_environment("GNOME_WORLD_CREDENTIAL_TARGET")
	OS.unset_environment("GNOME_WORLD_CREDENTIAL_SECRET")
	if exit_code != 0:
		_set_failure(str(output[0]) if not output.is_empty() else "")
		return "ERROR"
	var result := str(output[0]).strip_edges() if not output.is_empty() else ""
	if result.begins_with("ERROR"):
		_set_failure(result)
	return result

func _set_failure(detail: String) -> void:
	last_error = "Windows Credential Manager rejected the operation."
	if detail.contains("1312"):
		last_error = "This process has no Windows logon credential session (Win32 1312)."
