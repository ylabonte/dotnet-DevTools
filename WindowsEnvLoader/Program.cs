using WindowsEnvLoader;

if (args.Length > 0)
{
    return ConsoleRunner.Run(args);
}

Application.SetHighDpiMode(HighDpiMode.SystemAware);
Application.EnableVisualStyles();
Application.SetCompatibleTextRenderingDefault(false);
Application.Run(new MainWindow());

return 0;
