using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Reflection;
using System.Text.RegularExpressions;
using System.Drawing;
using System.Windows.Forms;

ApplicationConfiguration.Initialize();
Application.Run(new Installer());

sealed class Installer : Form {
    readonly string root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "simtoolkitpro");
    readonly Label status = new(), elapsed = new(), phase = new();
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
    protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); int dark=1; DwmSetWindowAttribute(Handle,20,ref dark,4); }
    readonly ProgressBar progress = new() { Dock = DockStyle.Top, Height = 18, Maximum = 13 };
    readonly TextBox output = new() { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, Dock = DockStyle.Fill, BackColor = Color.FromArgb(25,28,34), ForeColor = Color.Gainsboro, Font = new Font("Consolas", 10) };
    readonly Button install = new(), restore = new(), logs = new(), exit = new();
    readonly System.Windows.Forms.Timer timer = new() { Interval = 500 };
    readonly Stopwatch clock = new();
    bool busy;
    string? logPath;
    public Installer() {
        Text = "STKP Electron Patch | Community Edition";
        AutoScaleMode = AutoScaleMode.Dpi;
        Font = new Font("Segoe UI", 10);
        ClientSize = new Size(840,650); MinimumSize = new Size(740,560); StartPosition = FormStartPosition.CenterScreen;
        BackColor = Color.FromArgb(19,22,28); ForeColor = Color.Gainsboro;
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(24), ColumnCount = 1, RowCount = 8 };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));
        for(int i=0;i<6;i++) layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent,100)); layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        Controls.Add(layout);
        layout.Controls.Add(new Label { Text="STKP Electron Patch", Font=new Font("Segoe UI",23,FontStyle.Bold), AutoSize=true, Margin=new Padding(0,0,0,4) },0,0);
        layout.Controls.Add(new Label { Text="v1.0.1  •  Community Edition  •  Electron 43.9.1", AutoSize=true, ForeColor=Color.LightSkyBlue, Margin=new Padding(0,0,0,16) },0,1);
        status.AutoSize=true; status.Dock=DockStyle.Top; status.Margin=new Padding(0,0,0,16); layout.Controls.Add(status,0,2);
        phase.Text="Ready"; phase.AutoSize=true; phase.Margin=new Padding(0,0,0,6); layout.Controls.Add(phase,0,3);
        progress.Margin=new Padding(0,0,0,14); layout.Controls.Add(progress,0,4);
        var buttons=new FlowLayoutPanel { Dock=DockStyle.Top, AutoSize=true, WrapContents=true, Margin=new Padding(0,0,0,14) }; layout.Controls.Add(buttons,0,5);
        foreach(var pair in new[]{(install,"Install patch"),(restore,"Restore original"),(logs,"Open log folder"),(exit,"Exit")}) { pair.Item1.Text=pair.Item2; pair.Item1.AutoSize=true; pair.Item1.Padding=new Padding(12,7,12,7); pair.Item1.Margin=new Padding(0,0,8,4); pair.Item1.FlatStyle=FlatStyle.Flat; pair.Item1.FlatAppearance.BorderSize=0; pair.Item1.ForeColor=Color.White; pair.Item1.BackColor=Color.FromArgb(42,52,68); buttons.Controls.Add(pair.Item1); }
        install.BackColor=Color.FromArgb(36,86,170);
        exit.Visible=false; exit.Click += (_,_) => Close();
        output.BorderStyle=BorderStyle.FixedSingle; layout.Controls.Add(output,0,6);
        var footer=new FlowLayoutPanel { AutoSize=true, Dock=DockStyle.Top, Margin=new Padding(0,12,0,0) };
        elapsed.AutoSize=true; elapsed.Text="Unofficial community patch"; footer.Controls.Add(elapsed);
        var github=new LinkLabel { Text="GitHub project", AutoSize=true, LinkColor=Color.LightSkyBlue, ActiveLinkColor=Color.White, Margin=new Padding(16,0,0,0) };
        github.LinkClicked += (_,_) => Process.Start(new ProcessStartInfo("https://github.com/Delta-Charlie-DEV/STKP-Electron-Patch") { UseShellExecute=true });
        footer.Controls.Add(github); layout.Controls.Add(footer,0,7);
        install.Click += async (_,_) => await Run(false); restore.Click += async (_,_) => await Run(true);
        logs.Click += (_,_) => Process.Start(new ProcessStartInfo("explorer.exe", Path.GetTempPath()) { UseShellExecute=true });
        timer.Tick += (_,_) => elapsed.Text=$"Elapsed: {clock.Elapsed:mm\\:ss} • Unofficial community patch";
        FormClosing += (_,e) => { if(busy){e.Cancel=true; MessageBox.Show(this,"Wait until the operation finishes.");} };
        RefreshState();
    }
    void RefreshState() {
        bool original=File.Exists(Path.Combine(root+".original","SimToolkitPro.exe")), exists=File.Exists(Path.Combine(root,"SimToolkitPro.exe")), stage=Directory.Exists(root+".patch-stage");
        status.Text=(original?"Original backup detected — patch may be installed":exists?"SimToolkitPro installation detected":"Standard installation not found")+"\r\n"+root;
        install.Enabled=!busy&&exists&&!original&&!stage; restore.Enabled=!busy&&original&&exists;
        if(stage) status.Text+=" (staging directory exists)";
    }
    void Line(string s) {
        output.AppendText(s+Environment.NewLine);
        var m=Regex.Match(s,@"^\[(\d+)/13\]"); if(m.Success) { progress.Value=Math.Min(13,int.Parse(m.Groups[1].Value)); phase.Text=$"Step {progress.Value}/13  •  {progress.Value*100/13}% of steps"; }
        if(s.StartsWith("Log: ")) logPath=s[5..].Trim();
    }
    async Task Run(bool rollback) {
        if(busy)return;
        if(MessageBox.Show(this,rollback?"Restore the original application? User data will not be rolled back.":"Install the community patch? Save your work and close SimToolkitPro before continuing.",Text,MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes)return;
        busy=true; exit.Visible=false; RefreshState(); output.Clear(); progress.Value=0; phase.Text=rollback?"Restoring original…":"Preparing installation…"; clock.Restart(); timer.Start(); logPath=null;
        string dir=Path.Combine(Path.GetTempPath(),"stkp-gui-"+Guid.NewGuid().ToString("N"));
        try {
            Directory.CreateDirectory(dir); string script=Path.Combine(dir,"patch.ps1");
            using(var resource=Assembly.GetExecutingAssembly().GetManifestResourceStream("Patch.ps1") ?? throw new Exception("Embedded patch missing")) using(var file=File.Create(script)) resource.CopyTo(file);
            // Adapt only the interactive confirmation transport. The patch engine is unchanged.
            string source=File.ReadAllText(script); string old="(Read-Host \"$message [y/N]\") -match '^(y|yes|o|oui)$'";
            if(!source.Contains(old)) throw new Exception("Unexpected confirmation function");
            source=source.Replace(old,"[Console]::WriteLine('__STKP_CONFIRM__' + $message)\n    [Console]::ReadLine() -match '^(y|yes|o|oui)$'");
            File.WriteAllText(script,source,new System.Text.UTF8Encoding(true));
            var info=new ProcessStartInfo(Path.Combine(Environment.SystemDirectory,"WindowsPowerShell","v1.0","powershell.exe")) { UseShellExecute=false, CreateNoWindow=true, RedirectStandardOutput=true, RedirectStandardError=true, RedirectStandardInput=true };
            foreach(string a in new[]{"-NoProfile","-NonInteractive","-ExecutionPolicy","Bypass","-File",script}) info.ArgumentList.Add(a); if(rollback)info.ArgumentList.Add("-Restore");
            using var p=new Process { StartInfo=info }; p.Start();
            async Task Read(StreamReader reader,bool prompts) { while(await reader.ReadLineAsync() is string line) { if(prompts&&line.StartsWith("__STKP_CONFIRM__")) { var answer=MessageBox.Show(this,line["__STKP_CONFIRM__".Length..],Text,MessageBoxButtons.YesNo,MessageBoxIcon.Warning); await p.StandardInput.WriteLineAsync(answer==DialogResult.Yes?"y":"n"); await p.StandardInput.FlushAsync(); } else Line(line); } }
            await Task.WhenAll(Read(p.StandardOutput,true),Read(p.StandardError,false),p.WaitForExitAsync());
            bool success=p.ExitCode==0 && (rollback?!Directory.Exists(root+".original"):File.Exists(Path.Combine(root+".original","SimToolkitPro.exe"))&&File.Exists(Path.Combine(root,"SimToolkitPro.exe")));
            if(success) {progress.Value=13; phase.Text="Completed successfully"; Line("Operation completed."); exit.Visible=true;} else { phase.Text="Operation not completed"; Line($"Operation not completed (exit code {p.ExitCode}). Check the log above."); }
        } catch(Exception ex) { phase.Text="Operation failed"; Line(ex.ToString()); } finally { timer.Stop(); clock.Stop(); elapsed.Text=$"Elapsed: {clock.Elapsed:mm\\:ss} • Unofficial community patch"; busy=false; RefreshState(); output.SelectionStart=output.TextLength; output.ScrollToCaret(); try{Directory.Delete(dir,true);}catch{} }
    }
}
