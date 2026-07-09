namespace WindowsEnvLoader;

internal static class Program
{
    // WinForms interoperates with OLE (OpenFileDialog, ColorDialog, drag&drop, ...)
    // and therefore requires the main UI thread to run in single-threaded
    // apartment mode. Top-level statements don't apply [STAThread] automatically,
    // so we spell out an explicit Main.
    [STAThread]
    private static int Main(string[] args)
    {
        if (args.Length > 0)
        {
            return ConsoleRunner.Run(args);
        }

        ApplicationConfiguration.Initialize();
        Application.Run(new MainWindow());
        return 0;
    }
}
