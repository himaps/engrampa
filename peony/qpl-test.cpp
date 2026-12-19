/* QPluginLoader host-behavior test for the BambooZIP peony plugin (.qtmetadata)
 *
 * Built ONCE in the focal build job (g++ + Qt5 there), shipped in the dist
 * artifact, and executed in the verify-kylin container - where no compiler
 * exists and apt has maintainer-script blind spots - with only the host
 * libQt5Core runtime (dpkg -x'd from the Kylin archive).
 *
 * Design (API-compatible across Qt 5.x): uses QPluginLoader::rawMetadata()
 * (since 5.0) - the host loader's own parse of the .qtmetadata section.
 * An empty result means the host loader REJECTED the section (magic or
 * version-byte mismatch = the GFB-020 silent-skip scenario); a non-empty
 * result containing the expected version string means the host will load
 * the plugin and pass the version check in its plugin-manager.
 * (QPluginMetaData only exists from Qt 5.15 on - focal 5.12 lacks it, so
 * it is deliberately NOT used.)
 *
 * Usage: qpl-test <plugin.so> <expected-version>
 * Prints:  rawlen=<N> has_version=<yes|no>
 * Exit:    0 iff rawlen>0 AND the raw metadata contains the expected version.
 */
#include <QPluginLoader>
#include <QByteArray>
#include <cstdio>

int main(int argc, char** argv)
{
    if (argc < 3) {
        fprintf(stderr, "usage: qpl-test <plugin.so> <expected-version>\n");
        return 2;
    }
    QPluginLoader loader(argv[1]);
    QByteArray raw = loader.rawMetadata();
    bool ok = !raw.isEmpty() && raw.contains(QByteArray(argv[2]));
    printf("rawlen=%llu has_version=%s\n",
           (unsigned long long)raw.size(), ok ? "yes" : "no");
    return ok ? 0 : 1;
}
