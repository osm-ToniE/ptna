#!/bin/bash

echo $(date "+%Y-%m-%d %H:%M:%S %Z") "start: $(basename $0) $*"

# source $HOME/.ptna-config to overwrite the settings above
# and mybe to set some perl related variables (copied from .bashrc)

[ -f $HOME/.ptna-config ] && source $HOME/.ptna-config

# where can we find all the executables of PTNA

if [ -z "$PTNA_BIN" ]
then
    PTNA_BIN="$HOME/ptna/bin"
    export PATH="$PTNA_BIN:$HOME/bin:$PATH"
fi

# where can we find config files for osmium to split the planet file into pieces

PTNA_NETWORKS_LOC="${PTNA_NETWORKS_LOC:=/osm/ptna/ptna-networks}"

# we are working in PTNA_WORK_LOC

PTNA_WORK_LOC="${PTNA_WORK_LOC:=/osm/ptna/work}"

EXECUTION_MUTEX="$PTNA_WORK_LOC/$(basename $0)-Mutex.lock"
mkdir $EXECUTION_MUTEX 2> /dev/null
if [ $? -ne 0 ]
then
    LOCKED_AT=$(stat -c "%w" $EXECUTION_MUTEX)
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Execution has been locked by another task using MUTEX $EXECUTION_MUTEX, locked at $LOCKED_AT"
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "... terminating"
    exit 99
fi
LOCKED_AT=$(stat -c "%w" $EXECUTION_MUTEX)
echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Execution is now locked using MUTEX $EXECUTION_MUTEX, locked at $LOCKED_AT"

###############################################################
#
# start working for UTC-07, UTC-08 and UTC-09 - covers western part of North America
#
###############################################################

echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$(top -bn1 | grep -i '^.CPU')"
echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$(df | grep 'osm')"

if [ -f $PTNA_WORK_LOC/update-from-planet ]
then
    rm -f $PTNA_WORK_LOC/ptna-handle-continent-north-america.log
    for utc in UTC-07 UTC-08 UTC-09
    do
        rm -f $PTNA_WORK_LOC/ptna-handle-timezone-$utc.log
        rm -f $PTNA_WORK_LOC/log/ptna-*-$utc.log
    done

    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "ptna-handle-planet.sh UTC-07"
    ptna-handle-planet.sh UTC-07 > $PTNA_WORK_LOC/ptna-handle-planet-UTC-07.log 2>&1 < /dev/null

else
    # update from continent extracts from other server

    rm -f $PTNA_WORK_LOC/ptna-handle-planet-UTC-07.log

    # second time handling of north america this day, so append to log file
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "ptna-handle-continent.sh north-america"
    ptna-handle-continent.sh north-america >> $PTNA_WORK_LOC/ptna-handle-continent-north-america.log 2>&1 < /dev/null

    #echo $(date "+%Y-%m-%d %H:%M:%S %Z") "wait for the background job to finish"
    #wait
fi

echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$(top -bn1 | grep -i '^.CPU')"
echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$(df | grep 'osm')"

# when finished, start analysis of timezones (which include further extracts in e.g. UTC-07/*-osimium.config)

for utc in UTC-07 UTC-08 UTC-09
do
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "ptna-handle-timezone.sh $utc"

    ptna-handle-timezone.sh $utc > $PTNA_WORK_LOC/ptna-handle-timezone-$utc.log 2>&1 < /dev/null
done

echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$(top -bn1 | grep -i '^.CPU')"
echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$(df | grep 'osm')"

echo $(date "+%Y-%m-%d %H:%M:%S %Z") "removing no longer needed '*.osm.pbf'"

if [ $(ls -d ptna-cron-*-Mutex.lock 2> /dev/null | wc -l) -gt 1 ]
then
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Other cron job(s) are running, do not delete '*.osm.pbf' files"
    ls -d ptna-cron-*-Mutex.lock 2> /dev/null | grep -v "$(basename $EXECUTION_MUTEX)"
else
    for pbf in $(find $PTNA_WORK_LOC -name '*.osm.pbf' | grep -E -v 'planet\.|africa\.|america\.|asia\.|europe\.|oceania\.|russia\.')
    do
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "remove '$pbf'"
        rm -f "$pbf"
    done
fi

echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$(top -bn1 | grep -i '^.CPU')"
echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$(df | grep 'osm')"

if [ -d "$EXECUTION_MUTEX" ]
then
    LOCKED_AT=$(stat -c "%w" $EXECUTION_MUTEX)
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Release MUTEX $EXECUTION_MUTEX, has been locked at $LOCKED_AT"
    rmdir $EXECUTION_MUTEX
fi

echo $(date "+%Y-%m-%d %H:%M:%S %Z") "done: $(basename $0)"
