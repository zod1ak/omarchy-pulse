#include "processes.h"
#include <QtConcurrentRun>
#include <QDir>
#include <QFileInfo>
#include <algorithm>
#include <time.h>
#include <unistd.h>

static QString duration(qint64 seconds) {
    return QString("%1:%2:%3").arg(seconds/3600).arg(seconds/60%60,2,10,QChar('0'))
            .arg(seconds%60,2,10,QChar('0'));
}

Processes::Snapshot Processes::scan(const QHash<QString,quint64> &old, qint64 time) {
    Snapshot result;
    timespec now{};
    clock_gettime(CLOCK_BOOTTIME, &now);
    result.time = now.tv_sec*1000 + now.tv_nsec/1000000;
    const double hz = sysconf(_SC_CLK_TCK);
    const double page = sysconf(_SC_PAGESIZE)/1048576.0;
    QHash<uint,QString> users;
    QFile passwd("/etc/passwd");
    if (passwd.open(QIODevice::ReadOnly)) {
        for (const auto &line : passwd.readAll().split('\n')) {
            const auto fields = line.split(':');
            if (fields.size()>2) users.insert(fields[2].toUInt(),QString::fromUtf8(fields.first()));
        }
    }
    for (const auto &dir : QDir("/proc").entryList({"[0-9]*"},QDir::Dirs,QDir::Unsorted)) {
        QFile stat("/proc/"+dir+"/stat");
        if (!stat.open(QIODevice::ReadOnly)) continue;
        const auto line = stat.readAll();
        // Field 2 can contain spaces and closing parentheses.
        const auto end = line.lastIndexOf(')');
        const auto start = line.indexOf('(');
        const auto f = line.mid(end+2).split(' ');
        if (start<0 || end<=start || f.size()<22) continue;
        const auto name = QString::fromUtf8(line.mid(start+1,end-start-1)).simplified();
        const auto uid = QFileInfo(stat).ownerId();
        const auto user = users.value(uid,QString::number(uid));
        // PID alone is not unique across samples.
        const QString id = dir+":"+QString::fromLatin1(f[19]);
        const quint64 ticks = f[11].toULongLong()+f[12].toULongLong();
        result.ticks[id] = ticks;
        double cpu = -1;
        if (time && result.time>time && old.contains(id) && ticks>=old.value(id))
            cpu = (ticks-old.value(id))*100000.0/(hz*(result.time-time));
        result.entries.append(QVariantMap{
            {"id",id},{"pid",dir.toInt()},{"name",name},{"user",user},{"cpu",cpu},
            {"state",QString::fromLatin1(f[0])},{"ppid",f[1].toInt()},{"nice",f[16].toInt()},
            {"threads",f[17].toInt()},{"rss",f[21].toLongLong()*page},
            {"vm",f[20].toDouble()/1048576},{"ticks",ticks},{"runtime",duration(ticks/hz)},
            {"age",duration(qMax(0.0,result.time/1000.0-f[19].toDouble()/hz))}
        });
    }
    return result;
}

Processes::Processes() {
    connect(&watcher,&QFutureWatcher<Snapshot>::finished,this,[this] {
        pending = false;
        if (discard) return;
        snapshot = watcher.result();
        refresh();
    });
}

void Processes::sample() {
    if (pending) return;
    pending = true;
    discard = false;
    watcher.setFuture(QtConcurrent::run(&Processes::scan,snapshot.ticks,snapshot.time));
}

void Processes::reset() {
    discard = true;
    snapshot.ticks.clear();
}

void Processes::select(const QString &id) {
    selection = id;
    refresh();
}

void Processes::sortBy(const QString &key) {
    asc = key == column ? !asc : key=="name" || key=="user" || key=="pid";
    column = key;
    refresh();
}

void Processes::search(const QString &text) {
    query = text.trimmed();
    refresh();
}

void Processes::refresh() {
    const bool text = column=="name" || column=="user";
    std::sort(snapshot.entries.begin(),snapshot.entries.end(),[&](const auto &a,const auto &b) {
        const auto x=a.value(column), y=b.value(column);
        if (x==y) return a.value("pid").toInt()<b.value("pid").toInt();
        if (column=="cpu" && (x.toDouble()<0 || y.toDouble()<0)) return y.toDouble()<0;
        const bool less=text ? x.toString()<y.toString() : x.toDouble()<y.toDouble();
        return asc ? less : !less;
    });
    selected.clear();
    filtered.clear();
    for (const auto &row : std::as_const(snapshot.entries)) {
        if (row.value("id")==selection) selected=row;
        if (query.isEmpty() || row.value("name").toString().contains(query,Qt::CaseInsensitive)
                || row.value("user").toString().contains(query,Qt::CaseInsensitive)
                || row.value("pid").toString().contains(query))
            filtered.append(row);
    }
    emit changed();
}
