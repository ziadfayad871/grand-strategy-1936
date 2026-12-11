using System;
using System.IO;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>Finds the repository root from the test binary so tests read the committed data, not a copy.</summary>
    public static class RepoPaths
    {
        private static string _root;

        public static string Root
        {
            get
            {
                if (_root != null) return _root;
                DirectoryInfo directory = new DirectoryInfo(AppContext.BaseDirectory);
                while (directory != null)
                {
                    if (File.Exists(Path.Combine(directory.FullName, "GrandStrategy.sln")))
                    {
                        _root = directory.FullName;
                        return _root;
                    }
                    directory = directory.Parent;
                }
                throw new InvalidOperationException("could not find the repository root from " + AppContext.BaseDirectory);
            }
        }

        public static string MapFile { get { return Path.Combine(Root, "data", "provinces", "world-1936.gsmap"); } }

        public static string ManifestFile { get { return Path.Combine(Root, "data", "provinces", "world-1936.manifest.json"); } }

        public static string ModernMapFile { get { return Path.Combine(Root, "data", "provinces", "world-2026.gsmap"); } }

        public static string ModernManifestFile { get { return Path.Combine(Root, "data", "provinces", "world-2026.manifest.json"); } }

        public static string FlagDirectory { get { return Path.Combine(Root, "data", "flags", "png-by-tag"); } }
    }
}
