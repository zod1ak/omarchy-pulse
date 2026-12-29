#include "processes.h"
#include <QtConcurrentRun>
#include <QDir>
#include <QFileInfo>
#include <algorithm>
#include <csignal>
#include <sys/pidfd.h>
#include <cerrno>
#include <cstring>
#include <time.h>
#include <unistd.h>

static bool allowed(int pid, uint owner, const QString &name, const QString &state) {
    static const QStringList session = {"Hyprland","systemd","dbus-broker","dbus-daemon","hyprlock"};
    return pid>1 && pid!=getpid() && owner==getuid() && owner!=0 && geteuid()==getuid()
        && !session.contains(name,Qt::CaseInsensitive) && !name.isEmpty()
        && state!="Z" && state!="X" && state!="t";
}

static int signalFor(const QString &op, const QString &state) {
    if (op=="kill") return SIGKILL;
    if (state=="T") return op=="resume" ? SIGCONT : 0;
    if (op=="stop") return SIGSTOP;
    if (op=="term") return SIGTERM;
    return 0;
}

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
            {"mine",uid==getuid()},{"allowed",allowed(dir.toInt(),uid,name,QString::fromLatin1(f[0]))},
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

Processes::~Processes() {
    if (targetFd>=0) close(targetFd);
}

void Processes::setFilter(const QString &value) {
    if (value!="all" && value!="mine" && value!="stopped") return;
    scope=value;
    refresh();
}

void Processes::cancel() {
    if (targetFd>=0) close(targetFd);
    targetFd=-1;
    action.clear();
    message.clear();
    emit actionChanged();
}

void Processes::prepare(const QString &operation) {
    cancel();
    if (!selected.value("allowed").toBool() ||
        !signalFor(operation,selected.value("state").toString())) {
        message=tr("Action unavailable for this process.");
    } else {
        // Keep a kernel handle to the exact process throughout confirmation.
        targetFd=pidfd_open(selected.value("pid").toInt(),0);
        if (targetFd<0) {
            message=tr("Cannot open process: %1").arg(QString::fromLocal8Bit(strerror(errno)));
        } else {
            targetName=selected.value("name").toString();
            action=operation;
        }
    }
    emit actionChanged();
}

void Processes::confirm() {
    if (targetFd<0 || action.isEmpty()) return;
    const int pid=selected.value("pid").toInt();
    QFile stat(QString("/proc/%1/stat").arg(pid));
    const auto line=stat.open(QIODevice::ReadOnly) ? stat.readAll() : QByteArray();
    const auto end=line.lastIndexOf(')');
    const auto start=line.indexOf('(');
    const auto fields=line.mid(end+2).split(' ');
    const auto name=QString::fromUtf8(line.mid(start+1,end-start-1)).simplified();
    const QString state=QString::fromLatin1(fields.value(0));
    const int sig=signalFor(action,state);
    const QString id=QString::number(pid)+":"+QString::fromLatin1(fields.value(19));
    if (!sig || start<0 || end<=start || selection!=id || name!=targetName ||
        !allowed(pid,QFileInfo(stat).ownerId(),name,state)) {
        message=tr("Process changed or ended. No signal sent.");
    } else if (pidfd_send_signal(targetFd,sig,nullptr,0)<0) {
        message=tr("Signal failed: %1").arg(QString::fromLocal8Bit(strerror(errno)));
    } else {
        const char *label=sig==SIGKILL ? "SIGKILL" : sig==SIGTERM ? "SIGTERM" :
                          sig==SIGSTOP ? "SIGSTOP" : "SIGCONT";
        message=tr("%1 sent to PID %2").arg(label).arg(pid);
    }
    close(targetFd);
    targetFd=-1;
    action.clear();
    emit actionChanged();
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
    cancel();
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
        if (scope=="mine" && !row.value("mine").toBool()) continue;
        if (scope=="stopped" && row.value("state")!="T") continue;
        if (query.isEmpty() || row.value("name").toString().contains(query,Qt::CaseInsensitive)
                || row.value("user").toString().contains(query,Qt::CaseInsensitive)
                || row.value("pid").toString().contains(query))
            filtered.append(row);
    }
    if (!action.isEmpty() && (!selected.value("allowed").toBool() ||
        selected.value("name").toString()!=targetName || !signalFor(action,selected.value("state").toString()))) {
        cancel();
        message=tr("Process changed or ended. No signal sent.");
        emit actionChanged();
    }
    emit changed();
}
