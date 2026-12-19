/* QPluginLoader host-behavior test for the BambooZIP peony plugin (.qtmetadata)
 *
 * Built ONCE in the focal build job (g++ + Qt5 there), shipped in the dist
 * artifact, and executed in the verify-kylin container - where no compiler
 * exists and apt has maintainer-script blind spots - with only the host
 * libQt5Core runtime (dpkg -x'd from the Kylin archive).
 *
 * Usage: qpl-test <plugin.so>
 * Prints: IID=<...> version=<...>
 * The verify-kylin gate asserts version equals the expected value for BOTH
 * an official peony plugin (control - proves the harness) and our plugin
 * (the actual GFB-020 host-skip check).
 */
#include <QPluginLoader>
#include <qpluginmeta.h>   /* Qt 5.12: 旧式小写头文件名 (PascalCase 是 5.15+ 才有的) */
#include <cstdio>

int main(int argc, char** argv)
{
    if (argc < 2) {
        fprintf(stderr, "usage: qpl-test <plugin.so>\n");
        return 2;
    }
    QPluginLoader loader(argv[1]);
    QPluginMetaData m = loader.metaData();
    printf("IID=%s version=%s\n",
           m.id().toUtf8().constData(),
           m.value("version").toString().toUtf8().constData());
    return 0;
}
