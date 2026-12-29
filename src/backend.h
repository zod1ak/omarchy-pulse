#pragma once
#include <QProcess>
#include <QVariantMap>

class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap data READ data NOTIFY changed)
public:
    Backend();
    ~Backend() override;
    QVariantMap data() const { return metrics; }
    Q_INVOKABLE void sample();
    Q_INVOKABLE void reset();
signals:
    void changed();
private:
    QVariantMap metrics;
    QHash<QByteArray, QPair<quint64,quint64>> previous;
    QString sensor;
    QProcess gpu;
    bool acceptGpu = false;
};
