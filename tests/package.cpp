// Reads an extracted release with VISE's own package code: package.exe <folder with "packages">
#include <vise/mod_package.hpp>
#include <iostream>

int main(int argc, char** argv)
{
    namespace mp = vise::mod_package;
    if (argc != 2)
        return 2;
    const auto scan = mp::scan_packages(std::filesystem::path(argv[1]) / "packages");
    const auto plugins = mp::package_plugin_load_list(scan);
    std::cout << scan.active.size() << " active, " << scan.invalid.size() << " invalid, " << plugins.size() << " plugin(s)\n";
    for (const auto& plugin : plugins)
        std::cout << plugin.package_id << ": " << plugin.path.string() << "\n";
    return scan.active.size() == 1 && scan.invalid.empty() && scan.root_error.empty() && plugins.size() == 1 ? 0 : 1;
}
