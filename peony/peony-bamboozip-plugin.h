/* -*- Mode: C++; tab-width: 4; indent-tabs-mode: nil; c-basic-offset: 4 -*- */
/*
 * BambooZIP 的 peony-qt(UKUI 文件管理器)右键菜单插件
 *
 * Copyright (C) 2026 Free Software Foundation, Inc.
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 */

#ifndef PEONY_BAMBOOZIP_PLUGIN_H
#define PEONY_BAMBOOZIP_PLUGIN_H

#include <QObject>
#include <QAction>
#include <QIcon>
#include <QList>
#include <QString>
#include <QStringList>

#include "peony-qt/plugin-iface.h"
#include "peony-qt/menu-plugin-iface.h"

class PeonyBamboozipPlugin : public QObject, public Peony::MenuPluginInterface
{
    Q_OBJECT
    Q_INTERFACES(Peony::MenuPluginInterface)
    // .qtmetadata 宿主版本门禁(GFB-020): 宿主 peony 的 plugin-manager.cpp 做
    // MetaData.value("version") != VERSION → continue, 版本缺失/不符 = 插件被
    // 静默跳过(无日志、无菜单)。Qt 5.12 的 moc 不支持 Q_PLUGIN_METADATA 的 FILE
    // 参数(7kylin1 首试实证: .so 的 .qtmetadata 里没有版本串), 版本必须走
    // Q_CLASSINFO —— moc 把 Q_CLASSINFO 值序列化进 .qtmetadata 的 "MetaData"
    // (与官方 peony 插件的元数据同构)。值必须与宿主 libpeony 的 qmake
    // VERSION(当前 3.2.2)一致; 变更时同步改 peony/bamboozip-plugin.json 与
    // meson 选项 peony-plugin-version(setup 期三方交叉校验; 构建自检保证 .so 已嵌入)。
    Q_PLUGIN_METADATA(IID "org.ukui.peony-qt.plugin-iface.MenuPluginInterface")
    Q_CLASSINFO("version", "3.2.2")

public:
    explicit PeonyBamboozipPlugin (QObject *parent = nullptr);

    Peony::PluginInterface::PluginType pluginType() override {
        return Peony::PluginInterface::MenuPlugin;
    }
    const QString name() override { return QStringLiteral ("BambooZIP Compress Plugin"); }
    const QString description() override {
        return QStringLiteral ("One-click compress actions powered by BambooZIP");
    }
    const QIcon icon() override { return QIcon::fromTheme (QStringLiteral ("bamboozip")); }
    void setEnable(bool enable) override { m_enabled = enable; }
    bool isEnable() override { return m_enabled; }

    QString testPlugin() override { return QStringLiteral ("ok"); }

    QList<QAction *> menuActions(Peony::MenuPluginInterface::Types types,
                                 const QString                   &uri,
                                 const QStringList               &selectionUris) override;

private:
    bool m_enabled = true;
};

#endif /* PEONY_BAMBOOZIP_PLUGIN_H */
