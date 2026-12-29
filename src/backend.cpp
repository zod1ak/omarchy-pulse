#include "backend.h"
#include <QDir>
#include <QTime>

static QByteArray readFile(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll().trimmed() : QByteArray();
}

Backend::Backend() {
    for (const auto &line : readFile("/proc/cpuinfo").split('\n')) {
        if (!line.startsWith("model name")) continue;
        metrics["model"] = QString::fromUtf8(line).section(':',1).section('@',0,0)
            .remove("(R)").remove("(TM)").remove(" CPU").simplified();
        break;
    }
    QDir dir("/sys/class/hwmon");
    for (const QString &entry : dir.entryList({"hwmon*"}, QDir::Dirs)) {
        const QString path = dir.filePath(entry);
        if (readFile(path+"/name") == "coretemp") sensor = path+"/temp1_input";
    }
    metrics["gpu"] = -1;
    connect(&gpu, &QProcess::finished, this, [this](int code) {
        const auto values = gpu.readAllStandardOutput().trimmed().split(',');
        if (!acceptGpu) return;
        bool ok = false;
        const int load = values.value(1).trimmed().toInt(&ok);
        metrics["gpu"] = -1;
        if (!code && values.size() == 5 && ok) {
            metrics["gpu"] = load;
            metrics["card"] = QString::fromUtf8(values[0]).remove("NVIDIA ");
            metrics["gpuTemp"] = qRound(values[2].toDouble());
            metrics["vram"] = values[3].toDouble()/1024;
            metrics["capacity"] = values[4].toDouble()/1024;
        }
        emit changed();
    });
    connect(&gpu, &QProcess::started, this, [this] {
        acceptGpu = true;
    });
    sample();
}

Backend::~Backend() {
    reset();
    if (gpu.state()!=QProcess::NotRunning) gpu.waitForFinished(500);
}

void Backend::reset() {
    tasks.reset();
    previous.clear();
    acceptGpu = false;
    if (gpu.state()!=QProcess::NotRunning) gpu.kill();
}

void Backend::sample() {
    tasks.sample();
    metrics["clock"] = QTime::currentTime().toString("HH:mm:ss");
    QVariantList threads;
    metrics["cpu"] = -1;
    for (const auto &line : readFile("/proc/stat").split('\n')) {
        if (!line.startsWith("cpu")) break;
        const auto fields = line.simplified().split(' ');
        quint64 total = 0;
        for (int i=1; i<=8; ++i) total += fields.value(i).toULongLong();
        const quint64 idle = fields.value(4).toULongLong()+fields.value(5).toULongLong();
        const auto old = previous.value(fields.first());
        previous[fields.first()] = {total,idle};
        const int load = old.first && total>old.first
            ? qBound(0,qRound(100*(1-(double(idle)-old.second)/(total-old.first))),100) : -1;
        if (fields.first()=="cpu") metrics["cpu"]=load;
        else threads.append(load);
    }
    metrics["cores"]=threads;
    metrics["temp"]=sensor.isEmpty() ? 0 : qRound(readFile(sensor).toDouble()/1000);
    double total=0, available=-1;
    for (const auto &line : readFile("/proc/meminfo").split('\n')) {
        const double gib=line.simplified().split(' ').value(1).toDouble()/1048576;
        if (line.startsWith("MemTotal:")) total=gib;
        if (line.startsWith("MemAvailable:")) available=gib;
    }
    metrics["ram"]=total>0 && available>=0 ? qRound(100*(total-available)/total) : -1;
    metrics["used"]=total-available;
    metrics["total"]=total;
    if (gpu.state()==QProcess::NotRunning)
        gpu.start("nvidia-smi",{"-i","0","--query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total",
                                "--format=csv,noheader,nounits"});
    emit changed();
}
