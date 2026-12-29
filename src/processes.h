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
    Q_PROPERTY(QString pendingAction READ pendingAction NOTIFY actionChanged)
    Q_PROPERTY(QString feedback READ feedback NOTIFY actionChanged)
    Q_PROPERTY(QString filter READ filter NOTIFY changed)
public:
    Processes();
    ~Processes() override;
    void sample();
    void reset();
    QVariantList rows() const { return filtered; }
    int total() const { return snapshot.entries.size(); }
    QString sortKey() const { return column; }
    bool ascending() const { return asc; }
    QVariantMap detail() const { return selected; }
    QString pendingAction() const { return action; }
    QString feedback() const { return message; }
    QString filter() const { return scope; }
    Q_INVOKABLE void setFilter(const QString &value);
    Q_INVOKABLE void prepare(const QString &operation);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void confirm();
    Q_INVOKABLE void sortBy(const QString &key);
    Q_INVOKABLE void search(const QString &text);
    Q_INVOKABLE void select(const QString &id);
signals:
    void changed();
    void actionChanged();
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
    QString action, message, targetName, scope="all";
    int targetFd = -1;
    bool asc = false, pending = false, discard = false;
};
