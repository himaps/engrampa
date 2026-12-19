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
    // FILE: moc 构建时读同目录的 bamboozip-plugin.json 嵌入 .qtmetadata。
    // peony 宿主侧 plugin-manager.cpp 做 value("version") != VERSION → continue,
    // 版本缺失/不符 = 插件被静默跳过(无日志、无菜单, GFB-020)。
    // 版本值必须与宿主 libpeony 的 qmake VERSION(当前 3.2.2)一致;
    // 变更时同步改本 json + meson 选项 peony-plugin-version(setup 期交叉校验)。
    Q_PLUGIN_METADATA(IID "org.ukui.peony-qt.plugin-iface.MenuPluginInterface"
                      FILE "bamboozip-plugin.json")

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
