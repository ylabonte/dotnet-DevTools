using System;
using System.Collections.Generic;
using System.CommandLine;
using System.IO;
using System.Text.Json;
using Microsoft.Win32;

namespace WindowsEnvLoader;

internal static class ConsoleRunner
{
    public static int Run(string[] args)
    {
        var jsonFileArg = new Argument<string>("jsonFile")
        {
            Description = ProgramResources.ProgramArgJsonFile
        };
        var deleteOpt = new Option<bool>("--delete", "-d")
        {
            DefaultValueFactory = _ => false,
            Description = ProgramResources.ProgramOptDelete
        };
        var yesOpt = new Option<bool>("--yes", "-y")
        {
            DefaultValueFactory = _ => false,
            Description = ProgramResources.ProgramOptYes
        };

        var rootCommand = new RootCommand(ProgramResources.ProgramDescription);
        rootCommand.Arguments.Add(jsonFileArg);
        rootCommand.Options.Add(deleteOpt);
        rootCommand.Options.Add(yesOpt);

        rootCommand.SetAction(parseResult => ProcessJsonFile(
            parseResult.GetValue(jsonFileArg)!,
            parseResult.GetValue(deleteOpt),
            parseResult.GetValue(yesOpt)));

        return rootCommand.Parse(args).Invoke();
    }

    private static int ProcessJsonFile(string jsonFile, bool delete, bool yes)
    {
        Dictionary<string, object>? envVars;

        Console.WriteLine(ProgramResources.ReadingUserEnvVarsFrom, jsonFile);
        using (var reader = new StreamReader(jsonFile))
        {
            try
            {
                var jsonString = reader.ReadToEnd();
                envVars = JsonSerializer.Deserialize<Dictionary<string, object>>(jsonString);
            }
            catch (ArgumentNullException)
            {
                Console.WriteLine(ProgramResources.GotNoJson);
                return 1;
            }
            catch (JsonException e)
            {
                Console.WriteLine(ProgramResources.JsonParseError, e.Message);
                return 1;
            }
        }

        if (envVars == null || envVars.Count < 1)
        {
            Console.WriteLine(ProgramResources.GotEmptyJson);
            return 0;
        }

        Console.WriteLine(ProgramResources.ReadNumVariables, envVars.Count);
        if (delete)
        {
            DeleteVariables(envVars, yes);
        }
        else
        {
            AddVariables(envVars, yes);
        }

        return 0;
    }

    private static void AddVariables(Dictionary<string, object>? envVars, bool yes)
    {
        if (envVars == null) return;
        foreach (var envVar in envVars)
        {
            var keyPress = ConsoleKey.Enter;
            do
            {
                Console.Write(ProgramResources.SettingUserEnvVar, envVar.Key, envVar.Value);
                if (yes)
                {
                    Console.WriteLine('.');
                }
                else
                {
                    Console.WriteLine(ProgramResources.QuestionYesNo);
                    keyPress = Console.ReadKey(false).Key;
                }

                if (yes || keyPress == ConsoleKey.Y)
                {
                    RegistryHelper.SetRegistryValue(Registry.CurrentUser, "Environment", envVar.Key, envVar.Value);
                }
            } while (!yes && keyPress != ConsoleKey.N && keyPress != ConsoleKey.Y);
        }
    }

    private static void DeleteVariables(Dictionary<string, object>? envVars, bool yes)
    {
        if (envVars == null) return;
        foreach (var envVar in envVars)
        {
            var keyPress = ConsoleKey.Enter;
            do
            {
                Console.Write(ProgramResources.DeletingUserEnvVar, envVar.Key);
                if (yes)
                {
                    Console.Write('.');
                }
                else
                {
                    Console.WriteLine(ProgramResources.QuestionYesNo);
                    keyPress = Console.ReadKey(false).Key;
                }

                if (yes || keyPress == ConsoleKey.Y)
                {
                    RegistryHelper.UnsetRegistryValue(Registry.CurrentUser, "Environment", envVar.Key);
                }
            } while (!yes && keyPress != ConsoleKey.N && keyPress != ConsoleKey.Y);
        }
    }
}

