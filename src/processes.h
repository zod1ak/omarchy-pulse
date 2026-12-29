#pragma once
#include <QFutureWatcher>
#include <QVariantMap>

class Processes : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList rows READ rows NOTIFY changed)
    Q_PROPERTY(int total READ total NOTIFY changed)
    Q_PROPERTY(QString sortKey READ sortKey NOTIFY changed)
    Q_PROPERTY(bool ascending READ ascending NOTIFY changed)
    Q_PROPERTY(QVariantMap detail READ detail NOTIFY changed)
public:
    Processes();
    void sample();
    void reset();
    QVariantList rows() const { return filtered; }
    int total() const { return snapshot.entries.size(); }
    QString sortKey() const { return column; }
    bool ascending() const { return asc; }
    QVariantMap detail() const { return selected; }
    Q_INVOKABLE void sortBy(const QString &key);
    Q_INVOKABLE void search(const QString &text);
    Q_INVOKABLE void select(const QString &id);
signals:
    void changed();
private:
    struct Snapshot {
        QList<QVariantMap> entries;
        QHash<QString,quint64> ticks;
        qint64 time = 0;
    };
    static Snapshot scan(const QHash<QString,quint64> &old, qint64 time);
    void refresh();
    Snapshot snapshot;
    QFutureWatcher<Snapshot> watcher;
    QVariantList filtered;
    QVariantMap selected;
    QString column = "cpu", query, selection;
    bool asc = false, pending = false, discard = false;
};
