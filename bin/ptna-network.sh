#!/bin/bash

#
# Public Transport Network Analysis of a single network
#

OSM_DATA_COPYRIGHT="The data included in this document is from www.openstreetmap.org. The data is made available under ODbL."

PTNA_NETWORK_CALL_TIME=$(date --utc "+%s")
PTNA_NETWORK_OPTIONS="$@"

if [ -z "$PTNA_TARGET_LOC"     -o \
     -z "$PTNA_RESULTS_LOC"    -o \
     -z "$PTNA_NETWORKS_LOC"   -o \
     -z "$PTNA_WORK_LOC"            ]
then
    echo " ...unset global variable(s)"
    [ -z "$PTNA_TARGET_LOC"       ] && echo "Please specify: PTNA_TARGET_LOC as environment variable outside the tools"
    [ -z "$PTNA_RESULTS_LOC"      ] && echo "Please specify: PTNA_RESULTS_LOC as environment variable outside the tools"
    [ -z "$PTNA_NETWORKS_LOC"     ] && echo "Please specify: PTNA_NETWORKS_LOC as environment variable outside the tools"
    [ -z "$PTNA_WORK_LOC"         ] && echo "Please specify: PTNA_WORK_LOC as environment variable outside the tools"
    echo "... terminating"
    exit 1
fi


SETTINGS_DIR="."


TEMP=$(getopt -o acCefgGhilLmoOpPruwWS: --long analyze,clean-created,clean-downloaded,use-extracts,get-routes,get-talk,force-download,help,inject,logging,log-delete,modiify-routes-data,overpass-query,overpass-query-on-zero-xml,push-routes,push-talk,get-routes-raw,update-result,watch-routes,watch-talk,settings-dir: -n 'ptna-network.sh' -- "$@")

if [ $? != 0 ] ; then echo "Terminating..." ; exit 2 ; fi

eval set -- "$TEMP"

while true ; do
    case "$1" in
        -a|--analyze)                       analyze=true                    ; shift ;;
        -c|--clean-created)                 cleancreated=true               ; shift ;;
        -C|--clean-downloaded)              cleandownloaded=true            ; shift ;;
        -e|--use-extracts)                  use_extracts=true ; overpassquery=false ; overpassqueryonzeroxml=false ; shift ;;
        -f|--force-download)                forcedownload=true              ; shift ;;
        -g|--get-routes)                    getroutes=true                  ; shift ;;
        -G|--get-talk)                      gettalk=true                    ; shift ;;
        -h|--help)                          help=true                       ; shift ;;
        -i|--inject)                        inject=true                     ; shift ;;
        -l|--logging)                       logging=true                    ; shift ;;
        -L|--log-delete)                    deletelog=true ; logging=true   ; shift ;;
        -m|--modify-routes-data)            modify=true                     ; shift ;;
        -o|--overpass-query)                overpassquery=true  ; overpassqueryonzeroxml=false ; use_extracts=false ; shift ;;
        -O|--overpass-query-on-zero-xml)    overpassqueryonzeroxml=true  ; overpassquery=false ; use_extracts=false ; shift ;;
        -p|--push-routes)                   pushroutes=true                 ; shift ;;
        -P|--push-talk)                     pushtalk=true                   ; shift ;;
        -r|--get-routes-raw)                getroutesraw=true               ; shift ;;
        -u|--update-result)                 updateresult=true               ; shift ;;
        -w|--watch-routes)                  watchroutes=true                ; shift ;;
        -W|--watch-talk)                    watchtalk=true                  ; shift ;;
        -S|--settings_dir)                  SETTINGS_DIR=$2                 ; shift 2 ;;
        --) shift ; break ;;
        *) echo "Internal error!" ; exit 3 ;;
    esac
done


#
#
#

if [ -f "$SETTINGS_DIR/settings.sh" -a -r "$SETTINGS_DIR/settings.sh" ]
then
    . $SETTINGS_DIR/settings.sh              # source the settings.sh and 'import' shell network specific variables
else
    echo "$SETTINGS_DIR/settings.sh: file not found ... terminating"
    exit 4
fi


if [ -z "$PREFIX"          -o \
     -z "$OVERPASS_QUERY"  -o \
     -z "$ANALYSIS_OPTIONS"     ]
then
    echo "$SETTINGS_DIR/settings.sh file: unset variables(s)"
    [ -z "$PREFIX"           ] && echo "Please specify: PREFIX"
    [ -z "$OVERPASS_QUERY"   ] && echo "Please specify: OVERPASS_QUERY"
    [ -z "$ANALYSIS_OPTIONS" ] && echo "Please specify: ANALYSIS_OPTIONS"
    echo "... terminating"
    exit 5
fi

# on the web and in the work directory, the data will be stored in sub-directories
# PREFIX=DE-BY-MVV --> stored in SUB_DIR=DE/BY
# PREFIX=DE-BW-DING-SWU --> stored in SUB_DIR=DE/BW
# PREFIX=FR-IDF-entre-seine-et-foret --> stored in SUB_DIR=FR/IDF
# PREFIX=EU-Flixbus --> stored in SUB_DIR=EU

# PREFIX=FR-IDF-entre-seine-et-foret --> changed into in SUB_DIR=FR/IDF-entre-seine-et-foret
SUB_DIR=${PREFIX/-//}
# SUB_DIR=FR/IDF-entre-seine-et-foret --> changed into in SUB_DIR=FR/IDF/entre-seine-et-foret
SUB_DIR=${SUB_DIR/-//}
# SUB_DIR=FR/IDF/entre-seine-et-foret --> changed into in SUB_DIR=FR/IDF
SUB_DIR="${SUB_DIR%/*}"

COUNTRY_DIR="${PREFIX%%-*}"

WORK_LOC="$PTNA_WORK_LOC/$SUB_DIR"

EXECUTION_MUTEX="$WORK_LOC/$PREFIX-Mutex.lock"

ANALYSIS_QUEUE="$PTNA_WORK_LOC/ptna-analysis-queue-sqlite.db"

ROUTES_FILE="$PREFIX-Routes.txt"
INJECT_FILE="$PREFIX-Routes-Inject.txt"
SETTINGS_FILE="settings.sh"
TALK_FILE="$PREFIX-Talk.wiki"

HTML_FILE="$PREFIX-Analysis.html"
DIFF_FILE="$PREFIX-Analysis.html.diff"
DIFF_HTML_FILE="$PREFIX-Analysis.diff.html"
SAVE_FILE="$PREFIX-Analysis.html.save"
DETAILS_FILE="$PREFIX-Analysis-details.txt"
CATALOG_FILE="$PREFIX-catalog.json"
STATISTICS_DB="$PREFIX-Analysis-statistics.db"
SQ_OPTIONS="-init /dev/null -batch"

if [ -n "$OVERPASS_REUSE_ID" -a -z "$PTNA_EXTRACT_SOURCE" ]
then
    OSM_XML_FILE_ABSOLUTE="$PTNA_WORK_LOC/$OVERPASS_REUSE_ID-Data.xml"
else
    OSM_XML_FILE_ABSOLUTE="$WORK_LOC/$PREFIX-Data.xml"
fi

CALL_PARAMS="--server-response --read-timeout=1200 --tries=3 --wait=20 --no-verbose"

#
#
#

if [ ! -d "$WORK_LOC" ]
then
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Creating directory $WORK_LOC"
    mkdir -p $WORK_LOC

    # we need a temp folder with full access for webserver, ...
    mkdir -p $WORK_LOC/tmp
    chmod 777 $WORK_LOC $WORK_LOC/tmp

    if [ ! -d "$WORK_LOC" ]
    then
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Creating directory $WORK_LOC failed, terminating"
        exit 6
    fi

fi

#
# critical sections start here
# protect all work now with a MUTEX (realized by mkdir directory)
#

mkdir $EXECUTION_MUTEX 2> /dev/null
if [ $? -ne 0 ]
then
    LOCKED_AT=$(stat -c "%w" $EXECUTION_MUTEX)
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Execution has been locked by another task using MUTEX $EXECUTION_MUTEX, locked at $LOCKED_AT"
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "... terminating"
    exit 99
fi

#
# redirect logging to $PREFIX.log file
#

ret_code=0

if [ "$logging" = "true" ]
then
    if [ ! -d "$PTNA_WORK_LOC/log" ]
    then
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Creating directory $PTNA_WORK_LOC/log"
        mkdir -p $PTNA_WORK_LOC/log
    fi

    if [ -d "$PTNA_WORK_LOC/log" ]
    then
        if [ "$deletelog" = "true" ]
        then
            exec 1> $PTNA_WORK_LOC/log/$PREFIX.log 2>&1
            rm -f $WORK_LOC/$HTML_FILE.log
        else
            exec 1>> $PTNA_WORK_LOC/log/$PREFIX.log 2>&1
        fi
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Creating directory $PTNA_WORK_LOC/log failed, logging to STDOUT and STDERR"
    fi
fi


echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Start: ptna-network.sh $PTNA_NETWORK_OPTIONS"
LOCKED_AT=$(stat -c "%w" $EXECUTION_MUTEX)
echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Execution is now locked using MUTEX $EXECUTION_MUTEX, locked at $LOCKED_AT"

echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Init Statistics DB $WORK_LOC/$STATISTICS_DB"

ptna_columns="id INTEGER PRIMARY KEY AUTOINCREMENT, start INTEGER DEFAULT 0, stop INTEGER DEFAULT 0, options TEXT DEFAULT ''"
sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "CREATE TABLE IF NOT EXISTS ptna ($ptna_columns);"

download_columns="id INTEGER PRIMARY KEY, start INTEGER DEFAULT 0, stop INTEGER DEFAULT 0, wget_ret INTEGER DEFAULT 0, success INTEGER DEFAULT 0, attempt INTEGER DEFAULT 1, size INTEGER DEFAULT 0, osm_data INTEGER DEFAULT 0"
sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "CREATE TABLE IF NOT EXISTS download ($download_columns);"
sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "CREATE TABLE IF NOT EXISTS retry_download ($download_columns);"

routes_columns="id INTEGER PRIMARY KEY, start INTEGER DEFAULT 0, stop INTEGER DEFAULT 0, ret INTEGER DEFAULT 0, modified INTEGER DEFAULT 0, location TEXT DEFAULT '', size INTEGER DEFAULT 0"
sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "CREATE TABLE IF NOT EXISTS routes ($routes_columns);"

analysis_columns="id INTEGER PRIMARY KEY, start INTEGER DEFAULT 0, stop INTEGER DEFAULT 0, size INTEGER DEFAULT 0"
sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "CREATE TABLE IF NOT EXISTS analysis ($analysis_columns);"

updateresult_columns="id INTEGER PRIMARY KEY, start INTEGER DEFAULT 0, stop INTEGER DEFAULT 0, updated INTEGER DEFAULT 0, diff_lines INTEGER DEFAULT 0, html_changes INTEGER DEFAULT 0"
sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "CREATE TABLE IF NOT EXISTS updateresult ($updateresult_columns);"

sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO ptna (start,options) VALUES ($PTNA_NETWORK_CALL_TIME,'$PTNA_NETWORK_OPTIONS');"
PTNA_NETWORK_DB_ID=$(sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "SELECT seq FROM sqlite_sequence WHERE name='ptna';")
echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Statistic entries with id = $PTNA_NETWORK_DB_ID"


#
#
#

if [ "$cleancreated" = "true" ]
then
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Removing temporary files"
    rm -f $WORK_LOC/$HTML_FILE $WORK_LOC/$DIFF_FILE $WORK_LOC/$DIFF_HTML_FILE $WORK_LOC/$SAVE_FILE $OSM_XML_FILE_ABSOLUTE.part.*
    if [ -d $OSM_XML_FILE_ABSOLUTE.lock ]
    then
        rmdir $OSM_XML_FILE_ABSOLUTE.lock
    fi
    if [ -n "$PTNA_EXTRACT_SOURCE" ]
    then
        if [ $(basename $PTNA_EXTRACT_SOURCE | grep -E -c "^$PREFIX") -eq 1 ]
        then
            # delete only osm.pbf files which are not shared with other 'network' config settings
            # e.g. delete dedicated DE-BY-MVV.osm.pbf
            # e.g. do not delete shared ile-de-france.osm.pbf, used by FR-IDF-ceat and FR-IDF-cif and ...
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "remove WORK_LOC/PTNA_EXTRACT_SOURCE = '$WORK_LOC/$PTNA_EXTRACT_SOURCE'"
            rm -f "$WORK_LOC/$PTNA_EXTRACT_SOURCE"
        fi
    fi
fi

#
#
#

if [ "$cleandownloaded" = "true" ]
then
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Removing XML and Routes file"
#    rm -f $OSM_XML_FILE_ABSOLUTE $OSM_XML_FILE_ABSOLUTE.part.* $WORK_LOC/$ROUTES_FILE $WORK_LOC/$INJECT_FILE
    rm -f $OSM_XML_FILE_ABSOLUTE $OSM_XML_FILE_ABSOLUTE.part.* $WORK_LOC/$INJECT_FILE
    [ -d $OSM_XML_FILE_ABSOLUTE.lock ] && rmdir $OSM_XML_FILE_ABSOLUTE.lock
fi

#
#
#

if [ "$use_extracts" = "true" ]
then
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Use extracts from planet / country dumps"

    if [ -n "$PTNA_EXTRACT_SOURCE" -a -f "$WORK_LOC/$PTNA_EXTRACT_SOURCE" -a -s "$WORK_LOC/$PTNA_EXTRACT_SOURCE" ]
    then
        PTNA_EXTRACT_FILE="$WORK_LOC/$PTNA_EXTRACT_SOURCE"
        OSMIUM_CAT_INPUT="$PTNA_EXTRACT_FILE"
        start=$(date --utc "+%s")
        START_FILTER=$(date --date @$start "+%Y-%m-%d %H:%M:%S %Z")
        EXTRACT_SIZE=$(stat -c '%s' "$PTNA_EXTRACT_FILE")
        INPUTFORMAT="${PTNA_EXTRACT_FILE##*.}"
        OUTPUTFORMAT="${OSM_XML_FILE_ABSOLUTE##*.}"
        TS=$(osmium fileinfo "$PTNA_EXTRACT_FILE" | grep osmosis_replication_timestamp | head -1 | sed -e 's/^.*=//')
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Timestamp in '$PTNA_EXTRACT_FILE': '$TS'"

        AGE_IN_SECS=$(( $(date "+%s") - $(date "+%s" -d "$TS") ))

        if [ $AGE_IN_SECS -le 86400 ]        # age is max 24 hours
        then
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Checking for individual 'osmium tags-filter' files ..."

            PTNA_EXTRACT_FILE_filtered="$WORK_LOC/$PREFIX-osmium-filtered.$INPUTFORMAT"
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "remove PTNA_EXTRACT_FILE_filtered = '$PTNA_EXTRACT_FILE_filtered'"
            rm -f "$PTNA_EXTRACT_FILE_filtered"
            if [ -f "$SETTINGS_DIR/osmium-positive-filter.txt" -o -f "$SETTINGS_DIR/osmium-negative-filter.txt" ]
            then
                # whatever the PTNA_EXTRACT_FILE name is ($PRIFIX.osm.pbf or ../europe-filtered.osm.pbf, germay.osm.pbf, ...),
                # the filtered (any created) output file name will depend on $PREFIX
                OSMIUM_MERGE_EXTRACT_INPUT="$PTNA_EXTRACT_FILE_filtered"
                OSMIUM_CAT_INPUT="$PTNA_EXTRACT_FILE_filtered"

                if [ -f "$SETTINGS_DIR/osmium-positive-filter.txt" -a -f "$SETTINGS_DIR/osmium-negative-filter.txt" ]
                then
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Call 'ptna-filter-extract.sh --positive $SETTINGS_DIR/osmium-positive-filter.txt --negative $SETTINGS_DIR/osmium-negative-filter.txt --source $PTNA_EXTRACT_FILE --target $PTNA_EXTRACT_FILE_filtered'"
                    ptna-filter-extract.sh --positive "$SETTINGS_DIR/osmium-positive-filter.txt" --negative "$SETTINGS_DIR/osmium-negative-filter.txt" --source "$PTNA_EXTRACT_FILE" --target "$PTNA_EXTRACT_FILE_filtered"
                elif [ -f "$SETTINGS_DIR/osmium-positive-filter.txt" ]
                then
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Call 'ptna-filter-extract.sh --positive $SETTINGS_DIR/osmium-positive-filter.txt --source $PTNA_EXTRACT_FILE --target $PTNA_EXTRACT_FILE_filtered'"
                    ptna-filter-extract.sh --positive "$SETTINGS_DIR/osmium-positive-filter.txt" --source "$PTNA_EXTRACT_FILE" --target "$PTNA_EXTRACT_FILE_filtered"
                else
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Call 'ptna-filter-extract.sh --negative $SETTINGS_DIR/osmium-negative-filter.txt --source $PTNA_EXTRACT_FILE --target $PTNA_EXTRACT_FILE_filtered'"
                    ptna-filter-extract.sh --negative "$SETTINGS_DIR/osmium-negative-filter.txt" --source "$PTNA_EXTRACT_FILE" --target "$PTNA_EXTRACT_FILE_filtered"
                fi
            else
                OSMIUM_MERGE_EXTRACT_INPUT="$PTNA_EXTRACT_FILE"
                OSMIUM_CAT_INPUT="$PTNA_EXTRACT_FILE"
            fi

            OSMIUM_MERGE_EXTRACT_OUTPUT="$WORK_LOC/$PREFIX-osmium-merged.osm.$INPUTFORMAT"
            OSMIUM_GETID_ID_FILE="$WORK_LOC/$PREFIX-osmium-getid-id-file.txt"
            OSMIUM_GETID_OUTPUT="$WORK_LOC/$PREFIX-osmium-getid.osm.$INPUTFORMAT"
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "remove OSMIUM_MERGE_EXTRACT_OUTPUT = '$OSMIUM_MERGE_EXTRACT_OUTPUT'"
            rm -f "$OSMIUM_MERGE_EXTRACT_OUTPUT"
            if [ -n "$PTNA_EXTRACT_GETIDS" ]
            then
                # This is related to ptna issue #164 "Improve handling of missing/insufficient data when using planet extracts"
                # Second Step: retrieve missing data using 'osmium getid --id-file ...' and merge into "$WORK_LOC/$PREFIX-osmium-merged.osm.pbf"
                #
                # the data retrieved by 'osmium getid ...' will not be filtered -> PTNA reported that they were missing

                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Checking for input file for 'osmium getid --id-file=$OSMIUM_GETID_ID_FILE ...'"
                if [ -f "$OSMIUM_GETID_ID_FILE" -a -s "$OSMIUM_GETID_ID_FILE" ]
                then
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Lines: " $(wc -l $OSMIUM_GETID_ID_FILE)
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Find parent extract file '$PTNA_EXTRACT_GETIDS.osm.$INPUTFORMAT'"
                    PTNA_EXTRACT_PARENT=$(find $PTNA_WORK_LOC -type f -name "$PTNA_EXTRACT_GETIDS.osm.$INPUTFORMAT" | head -1)
                    if [ -n "$PTNA_EXTRACT_PARENT" ]
                    then
                        if [ -f "$PTNA_EXTRACT_PARENT" -a -s "$PTNA_EXTRACT_PARENT" ]
                        then
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Size: " $(stat -c '%s' "$PTNA_EXTRACT_PARENT") $PTNA_EXTRACT_PARENT
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Call 'osmium getid --verbose --verbose-ids --default-type=relation --add-referenced --fsync --id-file=$OSMIUM_GETID_ID_FILE --output-format=$INPUTFORMAT --overwrite --output $OSMIUM_GETID_OUTPUT --input-format=pbf $PTNA_EXTRACT_PARENT"
                            ionice -c Idle nice -n 19 \
                            osmium getid --verbose --verbose-ids --default-type=relation --add-referenced --fsync                                   \
                                         --id-file=$OSMIUM_GETID_ID_FILE                                                                            \
                                         --output-format=$INPUTFORMAT --overwrite --output $OSMIUM_GETID_OUTPUT                                     \
                                         --input-format=pbf $PTNA_EXTRACT_PARENT
                            osmium_ret=$?
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "osmium returned $osmium_ret (0 == all found, 1 == not all found, 2 == problems with command line arguments)"
                            if [ $osmium_ret -lt 2 ]
                            then
                                if [ $osmium_ret -eq 1 ]
                                then
                                    if [ -f $PTNA_WORK_LOC/log/$PREFIX.log ]
                                    then
                                        ERROR_GETID_NOTFOUND=$(grep -E ' Did not find .*? object' $PTNA_WORK_LOC/log/$PREFIX.log | sed -e 's/^.*Did not find //' -e 's/ object.*$//')
                                    else
                                        ERROR_GETID_NOTFOUND=1
                                    fi
                                else
                                    ERROR_GETID_NOTFOUND=0
                                fi
                                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Size: " $(stat -c '%s' "$OSMIUM_GETID_OUTPUT") $OSMIUM_GETID_OUTPUT
                                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Size: " $(stat -c '%s' "$OSMIUM_MERGE_EXTRACT_INPUT") $OSMIUM_MERGE_EXTRACT_INPUT
                                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Call 'osmium merge --verbose --fsync ---output-format=$INPUTFORMAT --overwrite --output=$OSMIUM_MERGE_EXTRACT_OUTPUT -input-format=$INPUTFORMAT $OSMIUM_MERGE_EXTRACT_INPUT $OSMIUM_GETID_OUTPUT'"
                                ionice -c Idle nice -n 19 \
                                osmium merge --verbose --fsync                                                                       \
                                             --output-format=$INPUTFORMAT --overwrite --output=$OSMIUM_MERGE_EXTRACT_OUTPUT          \
                                             --input-format=$INPUTFORMAT $OSMIUM_MERGE_EXTRACT_INPUT $OSMIUM_GETID_OUTPUT
                                osmium_ret=$?
                                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "osmium returned $osmium_ret (0 == all OK, 1 == error processing data, 2 == problems with command line arguments)"
                                if [ $osmium_ret -eq 0 ]
                                then
                                    if [ $(basename $OSMIUM_CAT_INPUT | grep -E -c "^$PREFIX") -eq 1 ]
                                    then
                                        # delete only osm.pbf files which are not shared with other 'network' config settings
                                        # e.g. delete dedicated DE-BY-MVV.osm.pbf
                                        # e.g. do not delete shared normandie.osm.pbf, used by FR-NOR-TER and FR-NOR-Nomad_Car and ...
                                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "remove OSMIUM_CAT_INPUT = '$OSMIUM_CAT_INPUT'"
                                        rm -f $OSMIUM_CAT_INPUT
                                    fi
                                    OSMIUM_CAT_INPUT="$OSMIUM_MERGE_EXTRACT_OUTPUT"
                                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "new OSMIUM_CAT_INPUT = '$OSMIUM_CAT_INPUT'"
                                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Size: " $(stat -c '%s' "$OSMIUM_CAT_INPUT") $OSMIUM_CAT_INPUT
                                else
                                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "remove OSMIUM_MERGE_EXTRACT_OUTPUT = '$OSMIUM_MERGE_EXTRACT_OUTPUT'"
                                    rm -f $OSMIUM_MERGE_EXTRACT_OUTPUT
                                fi
                            fi
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "remove OSMIUM_GETID_OUTPUT = '$OSMIUM_GETID_OUTPUT'"
                            rm -f $OSMIUM_GETID_OUTPUT
                        else
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Nothing to do: extract file '$PTNA_EXTRACT_PARENT' is not a file or empty"
                        fi
                    else
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Nothing to do: extract file '$PTNA_EXTRACT_GETIDS.osm.$INPUTFORMAT' not found in '$PTNA_WORK_LOC'"
                    fi
                else
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Nothing to do: file '$OSMIUM_GETID_ID_FILE' does not exist or is empty"
                fi
            fi

            #
            # now convert the input data (usually *.pbf*) into the output data (usually *.xml) and add the Timestamp and Copyright information
            #
            rm -f "$OSM_XML_FILE_ABSOLUTE"
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Call 'osmium cat --clean user --clean version --clean timestamp --clean uid --clean changeset ... $OSMIUM_CAT_INPUT ... --output $OSM_XML_FILE_ABSOLUTE' and add timestamp '$TS' to output file"
            ionice -c Idle nice -n 19 \
            osmium cat --clean user --clean version --clean timestamp --clean uid --clean changeset --fsync                                      \
                       --output-header="generator=https://ptna.openstreetmap.de osmosis_replication_timestamp=$TS copyright=$OSM_DATA_COPYRIGHT" \
                       --input-format "$INPUTFORMAT" "$OSMIUM_CAT_INPUT"                                                                         \
                       --output-format "$OUTPUTFORMAT" --overwrite --output "$OSM_XML_FILE_ABSOLUTE"

            osmium_ret=$?
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "osmium returned $osmium_ret (0 == all OK, 1 == error processing data, 2 == problems with command line arguments)"
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "remove PTNA_EXTRACT_FILE_filtered = '$PTNA_EXTRACT_FILE_filtered'"
            rm -f $PTNA_EXTRACT_FILE_filtered
            if [ $(basename $OSMIUM_CAT_INPUT | grep -E -c "^$PREFIX") -eq 1 ]
            then
                # delete only osm.pbf files which are not shared with other 'network' config settings
                # e.g. delete dedicated DE-BY-MVV.osm.pbf
                # e.g. do not delete shared normandie.osm.pbf, used by FR-NOR-TER and FR-NOR-Nomad_Car and ...
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "remove OSMIUM_CAT_INPUT = '$OSMIUM_CAT_INPUT'"
                rm -f $OSMIUM_CAT_INPUT
            fi

            #
            # finally, check if the output of the commands exists and has a reasonable size
            # if not, configure using Overpass-API
            #
            if [ -f "$OSM_XML_FILE_ABSOLUTE" -a -s "$OSM_XML_FILE_ABSOLUTE" ]
            then
                fsize=$(stat -c '%s' "$OSM_XML_FILE_ABSOLUTE")
                if [ "$fsize" -gt 4096 ]
                then
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "File '$OSM_XML_FILE_ABSOLUTE' first 10 lines:"
                    head -10 $OSM_XML_FILE_ABSOLUTE
                    OSM_BASE=$(head -10 $OSM_XML_FILE_ABSOLUTE | grep -F -m 1 'osmosis_replication_timestamp' | sed -e 's/^.*osmosis_replication_timestamp=//' -e 's/Z.*$/Z/')
                    if [ -n "$OSM_BASE" ]
                    then
                        OSM_BASE=$(date --date "$OSM_BASE" "+%Y-%m-%d %H:%M:%S %Z")
                    fi
                else
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'use extracts': result file '$OSM_XML_FILE_ABSOLUTE' is too small (size=$fsize), stop this execution"
                    # an empty $OSM_XML_FILE_ABSOLUTE indicates that the creation of the same failed and a retry via Overpass-API shall be triggered in a separate step (sequential execution)
                    rm -f $OSM_XML_FILE_ABSOLUTE
                    touch $OSM_XML_FILE_ABSOLUTE
                    inject=false
                    getroutes=false
                    analyze=false
                    updateresult=false
                fi
            else
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'use extracts': result file '$OSM_XML_FILE_ABSOLUTE' does not exist or is empty, stop this execution"
                # an empty $OSM_XML_FILE_ABSOLUTE indicates that the creation of the same failed and a retry via Overpass-API shall be triggered in a separate step (sequential execution)
                rm -f $OSM_XML_FILE_ABSOLUTE
                touch $OSM_XML_FILE_ABSOLUTE
                inject=false
                getroutes=false
                analyze=false
                updateresult=false
           fi

            stop=$(date --utc "+%s")
            END_FILTER=$(date --date @$stop "+%Y-%m-%d %H:%M:%S %Z")
        else
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'use extracts': time stamp = '$TS' in file '$PTNA_EXTRACT_FILE' is too old, stop this execution"
            # an empty $OSM_XML_FILE_ABSOLUTE indicates that the creation of the same failed and a retry via Overpass-API shall be triggered in a separate step (sequential execution)
            rm -f $OSM_XML_FILE_ABSOLUTE
            touch $OSM_XML_FILE_ABSOLUTE
            inject=false
            getroutes=false
            analyze=false
            updateresult=false
        fi
    else
        if [ -z "$PTNA_EXTRACT_SOURCE" ]
        then
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'use extracts' is not (yet) configured, for the time being, stop this execution"
        elif [ ! -f "$WORK_LOC/$PTNA_EXTRACT_SOURCE" ]
        then
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'use extracts': file '$WORK_LOC/$PTNA_EXTRACT_SOURCE' does not exist, stop this execution"
        else
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'use extracts': file '$WORK_LOC/$PTNA_EXTRACT_SOURCE' is empty, stop this execution"
        fi
        # an empty $OSM_XML_FILE_ABSOLUTE indicates that the creation of the same failed and a retry via Overpass-API shall be triggered in a separate step (sequential execution)
        rm -f $OSM_XML_FILE_ABSOLUTE
        touch $OSM_XML_FILE_ABSOLUTE
        inject=false
        getroutes=false
        analyze=false
        updateresult=false
   fi
fi

#
#
#

if [ "$forcedownload" = "true" ]
then
    overpassquery="true"

elif [ "$overpassquery" = "true" ]
then
    if [ "$OVERPASS_REUSE_ID" -a -f $OSM_XML_FILE_ABSOLUTE -a -s $OSM_XML_FILE_ABSOLUTE ]
    then
        last_mod=$(stat -c '%Y' $OSM_XML_FILE_ABSOLUTE)
        now=$(date '+%s')
        age=$(( $now - $last_mod ))

        if [ "$age" -lt 5400 ]
        then
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Skipping download via Overpass Query API to $OSM_XML_FILE_ABSOLUTE"
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Age of file: $age seconds is less than 5400 seconds = 1.5 hours"
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Use option -f if you want to force the download"
            overpassquery="false"
        fi
    fi
fi

#
#
#

if [ "$overpassqueryonzeroxml" = "true" ]
then
    if [ -f $OSM_XML_FILE_ABSOLUTE -a -s $OSM_XML_FILE_ABSOLUTE ]
    then
        if [ $OSM_XML_FILE_ABSOLUTE -nt $WORK_LOC/$HTML_FILE ]
        then
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "File '$OSM_XML_FILE_ABSOLUTE' exists and is newer than '$WORK_LOC/$HTML_FILE', starting analysis if requested"
       else
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "File '$OSM_XML_FILE_ABSOLUTE' exists and is older than '$WORK_LOC/$HTML_FILE', no further analysis required, terminating"
            PTNA_NETWORK_STOP_TIME=$(date --utc "+%s")
            sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "UPDATE ptna SET stop=$(date --utc "+%s") WHERE id=$PTNA_NETWORK_DB_ID;"
            if [ -d "$EXECUTION_MUTEX" ]
            then
                LOCKED_AT=$(stat -c "%w" $EXECUTION_MUTEX)
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Release execution MUTEX $EXECUTION_MUTEX, has been locked at $LOCKED_AT"
                rmdir $EXECUTION_MUTEX
            fi
            exit 0
        fi
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "File '$OSM_XML_FILE_ABSOLUTE' does not exist or is empty, starting download"
        overpassquery="true"
    fi
fi

#
#
#

if [ "$overpassquery" = "true" ]
then
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Calling Overpass-API for '$PREFIX'"

    if [ -d "$WORK_LOC" ]
    then
        OSM_XML_LOC=$(dirname $OSM_XML_FILE_ABSOLUTE)

        if [ ! -d "$OSM_XML_LOC" ]
        then
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Creating directory $OSM_XML_LOC"
            mkdir -p $OSM_XML_LOC
        fi

        if [ -d "$OSM_XML_LOC" ]
        then
            mkdir $OSM_XML_FILE_ABSOLUTE.lock
            if [ $? -ne 0 ]
            then
                # semaphore/mutex (directory) exists already: a parallel job is currently downloading the same data for a reuse
                # wait for that job to finish the download before skipping the own download
                # wait max 60 * 10 seconds = 10 minutes

                loops=100
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Another job is downloading the data in parallel, waiting for the completion"
                while [ -d $OSM_XML_FILE_ABSOLUTE.lock ]
                do
                    if [ $loops -le 0 ]
                    then
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "... waited too long for the completion"
                        break
                    fi
                    sleep 10
                    loops=$(( loops -1))
                done
                if [ $loops -gt 0 ]
                then
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "... proceeding without own download"
                fi
            else
                rm -f $OSM_XML_FILE_ABSOLUTE
                if [ -n "$PTNA_OVERPASS_API_SERVER" ]
                then
                    if [ $(echo "$OVERPASS_QUERY" | grep -F -c 'poly:') -eq 0 ]
                    then
                        # the alternative Overpass-API server has some problems with areas defined by a polygon and needs a larger timeout value than the default (180)
                        OVERPASS_QUERY=$(echo $OVERPASS_QUERY | \
                                        sed -e "s/overpass-api\.de/$PTNA_OVERPASS_API_SERVER/" \
                                            -e 's/http:/https:/'                               \
                                            -e 's/data=area/data=[timeout:900];area/')
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Overpass-API Query changed to '$OVERPASS_QUERY'"
                    fi
                fi

                START_DOWNLOAD=$(date "+%Y-%m-%d %H:%M:%S %Z")
                start=$(date --utc "+%s")
                DOWNLOAD_TRIES=1
                wget $CALL_PARAMS --user-agent="PTNA script on https://ptna.openstreetmap.de" --referer="https://ptna.openstreetmap.de" "$OVERPASS_QUERY" -O $OSM_XML_FILE_ABSOLUTE.part.$$
                wget_ret=$?
                END_DOWNLOAD=$(date "+%Y-%m-%d %H:%M:%S %Z")
                stop=$(date --utc "+%s")
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "wget returns $wget_ret"

                fsize=$(stat -c '%s' $OSM_XML_FILE_ABSOLUTE.part.$$)
                if [ "$fsize" -gt 0 ]
                then
                    if [ "$fsize" -lt 1000 ]
                    then
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "File '$OSM_XML_FILE_ABSOLUTE' is quite small: error during download?"
                    fi

                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "File '$OSM_XML_FILE_ABSOLUTE' first 10 lines:"
                    head -10 $OSM_XML_FILE_ABSOLUTE.part.$$
                    OSM_BASE=$(head -10 $OSM_XML_FILE_ABSOLUTE.part.$$ | grep -F -m 1 '<meta osm_base' | sed -e 's/^.*osm_base="//' -e 's/".*$//')
                    if [ -n "$OSM_BASE" ]
                    then
                        OSM_BASE=$(date --date "$OSM_BASE" "+%Y-%m-%d %H:%M:%S %Z")

                        OSM_BASE_SEC=$(date --utc --date "$OSM_BASE" "+%s")
                        NOW_SEC=$(date --utc "+%s")
                        OSM_AGE=$(( $NOW_SEC - $OSM_BASE_SEC ))
                        MAX_AGE=$(( 6 * 3600 ))
                        if [ $OSM_AGE -gt $MAX_AGE ]
                        then
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "OSM ($OSM_BASE) data is quite old : older than 6 hours"
                            #echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Simulating failure for '$OSM_XML_FILE_ABSOLUTE': zero size"
                            sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO download (id,start,stop,wget_ret,success,attempt,size,osm_data) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$wget_ret,1,1,$fsize,$OSM_BASE_SEC);"
                            #rm    $OSM_XML_FILE_ABSOLUTE.part.$$
                            #touch $OSM_XML_FILE_ABSOLUTE.part.$$
                        else
                            sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO download (id,start,stop,wget_ret,success,attempt,size,osm_data) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$wget_ret,1,1,$fsize,$OSM_BASE_SEC);"
                        fi
                    else
                        sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO download (id,start,stop,wget_ret,success,attempt,size,osm_data) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$wget_ret,0,1,$fsize,0);"
                    fi
                else
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Failure for wget for '$PREFIX'"
                    sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO download (id,start,stop,wget_ret,success,attempt,size,osm_data) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$wget_ret,0,1,$fsize,0);"
                fi

                fsize=$(stat -c '%s' $OSM_XML_FILE_ABSOLUTE.part.$$)
                if [ "$fsize" -eq 0 ]
                then
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Calling wget for '$PREFIX' a second time in 1 minute"
                    # try a second, but only a second time
                    sleep 60
                    START_DOWNLOAD=$(date "+%Y-%m-%d %H:%M:%S %Z")
                    start=$(date --utc "+%s")
                    DOWNLOAD_TRIES=2
                    wget $CALL_PARAMS --user-agent="PTNA script on https://ptna.openstreetmap.de" --referer="https://ptna.openstreetmap.de" "$OVERPASS_QUERY" -O $OSM_XML_FILE_ABSOLUTE.part.$$
                    wget_ret=$?
                    END_DOWNLOAD=$(date "+%Y-%m-%d %H:%M:%S %Z")
                    stop=$(date --utc "+%s")
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "wget returns $wget_ret"

                    fsize=$(stat -c '%s' $OSM_XML_FILE_ABSOLUTE.part.$$)
                    if [ "$fsize" -gt 0 ]
                    then
                        if [ "$fsize" -lt 1000 ]
                        then
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "File '$OSM_XML_FILE_ABSOLUTE' is quite small: error during download?"
                            sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO retry_download (id,start,stop,wget_ret,success,attempt,size,osm_data) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$wget_ret,0,$DOWNLOAD_TRIES,$fsize,0);"
                        fi

                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "File '$OSM_XML_FILE_ABSOLUTE' first 10 lines:"
                        head -10 $OSM_XML_FILE_ABSOLUTE.part.$$
                        OSM_BASE=$(head -10 $OSM_XML_FILE_ABSOLUTE.part.$$ | grep -F -m 1 '<meta osm_base' | sed -e 's/^.*osm_base="//' -e 's/".*$//')
                        if [ -n "$OSM_BASE" ]
                        then
                            OSM_BASE=$(date --date "$OSM_BASE" "+%Y-%m-%d %H:%M:%S %Z")

                            OSM_BASE_SEC=$(date --utc --date "$OSM_BASE" "+%s")
                            NOW_SEC=$(date --utc "+%s")
                            OSM_AGE=$(( $NOW_SEC - $OSM_BASE_SEC ))
                            MAX_AGE=$(( 6 * 3600 ))
                            if [ $OSM_AGE -gt $MAX_AGE ]
                            then
                                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "OSM ($OSM_BASE) data is quite old : older than 6 hours"
                                #echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Simulating failure for '$OSM_XML_FILE_ABSOLUTE': zero size"
                                sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO retry_download (id,start,stop,wget_ret,success,attempt,size,osm_data) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$wget_ret,1,$DOWNLOAD_TRIES,$fsize,$OSM_BASE_SEC);"
                                #rm    $OSM_XML_FILE_ABSOLUTE.part.$$
                                #touch $OSM_XML_FILE_ABSOLUTE.part.$$
                            else
                                sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO retry_download (id,start,stop,wget_ret,success,attempt,size,osm_data) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$wget_ret,1,$DOWNLOAD_TRIES,$fsize,$OSM_BASE_SEC);"
                            fi
                        else
                            sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO retry_download (id,start,stop,wget_ret,success,attempt,size,osm_data) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$wget_ret,1,$DOWNLOAD_TRIES,$fsize,0);"
                        fi
                    else
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Failure for wget for '$PREFIX'"
                        sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO retry_download (id,start,stop,wget_ret,success,attempt,size,osm_data) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$wget_ret,0,$DOWNLOAD_TRIES,$fsize,0);"
                    fi
                fi

                mv $OSM_XML_FILE_ABSOLUTE.part.$$ $OSM_XML_FILE_ABSOLUTE
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $OSM_XML_FILE_ABSOLUTE)
                rmdir $OSM_XML_FILE_ABSOLUTE.lock
            fi
        else
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Work dir $OSM_XML_LOC does not exist/could not be created"
        fi
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Work dir $WORK_LOC does not exist/could not be created"
    fi
fi

#
#
#

if [ "$inject" = "true" ]
then
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Inject GTFS catalog into Routes Data after reading in raw mode, writing to OSM-Wiki if there is a diff"

    if [ -d "$WORK_LOC" ]
    then
        if [ -n "$WIKI_ROUTES_PAGE" ]
        then
            if [ -f "$WORK_LOC/$CATALOG_FILE" ]
            then
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Reading raw routes Wiki page '$WIKI_ROUTES_PAGE' to file '$WORK_LOC/$INJECT_FILE'"
                log=$(ptna-wiki-page.pl --pull --page=$WIKI_ROUTES_PAGE --file=$WORK_LOC/$INJECT_FILE 2>&1)
                ret=$?
                echo $log | sed -e 's/ \([0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9] \)/\n\1/g'
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "ptna-wiki-page.pl returned $ret"
                if [ -f "$WORK_LOC/$INJECT_FILE" ]
                then
                    ROUTES_SIZE="$(stat -c '%s' $WORK_LOC/$INJECT_FILE)"
                    ROUTES_TIMESTAMP_UTC="$(echo $log | grep -F "timestamp =" | sed -e 's/.*timestamp\s*=\s*\(20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z\).*/\1/')"
                    ROUTES_TIMESTAMP_LOC="$(date --date "$ROUTES_TIMESTAMP_UTC" '+%Y-%m-%d %H:%M:%S %Z' | sed -e 's/ \([+-][0-9]*\)$/ UTC\1/')"
                    if [ $(grep -c '#REDIRECT *\[\[' $WORK_LOC/$INJECT_FILE) -eq 0 ]
                    then
                        modified="$(date --utc --date "$ROUTES_TIMESTAMP_UTC" '+%s')"
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $WORK_LOC/$INJECT_FILE)
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "calling: ptnaFillCsvData.py --routes $WORK_LOC/$CATALOG_FILE --template $WORK_LOC/$INJECT_FILE --outfile $WORK_LOC/$ROUTES_FILE.new"
                        ptnaFillCsvData.py --routes $WORK_LOC/$CATALOG_FILE --template $WORK_LOC/$INJECT_FILE --outfile $WORK_LOC/$INJECT_FILE.new
                        ret=$?
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "ptnaFillCsvData.py returned $ret"
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $WORK_LOC/$INJECT_FILE.new)
                        diff $WORK_LOC/$INJECT_FILE $WORK_LOC/$INJECT_FILE.new > $WORK_LOC/$INJECT_FILE.diff
                        diff_size=$(stat -c '%s' $WORK_LOC/$INJECT_FILE.diff)
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Diff size:  $diff_size $WORK_LOC/$INJECT_FILE"
                        if [ $diff_size -gt 0 ]
                        then
                            mv $WORK_LOC/$INJECT_FILE.new $WORK_LOC/$INJECT_FILE
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Writing Routes file '$WORK_LOC/$INJECT_FILE' to Wiki page '$WIKI_ROUTES_PAGE'"
                            log=$(ptna-wiki-page.pl --push --page=$WIKI_ROUTES_PAGE --file=$WORK_LOC/$INJECT_FILE --summary="GTFS to CSV injection" 2>&1)
                            ret=$?
                            echo $log | sed -e 's/ \([0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9] \)/\n\1/g'
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "ptna-wiki-page.pl returned $ret"
                            sleep 10   # to avoid being blocked by rate limit of wiki
                        else
                            rm -f $WORK_LOC/$INJECT_FILE.new
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$WIKI_ROUTES_PAGE not changed by injection"
                        fi
                        rm -f $WORK_LOC/$INJECT_FILE.diff
                    else
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'$INJECT_FILE' includes a '#REDIRECT'"
                    fi
                else
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Downloading '$INJECT_FILE' failed"
                fi
            else
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$WORK_LOC/$CATALOG_FILE not available, no injection"
            fi
        else
            if [ -f "$SETTINGS_DIR/$ROUTES_FILE" ]
            then
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'$ROUTES_FILE' provided by GitHub"
            else
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "no file: '$ROUTES_FILE'"
            fi
        fi
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Work dir $WORK_LOC does not exist/could not be created"
    fi

fi

#
#
#

if [ "$modify" = "true" ]
then
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Modifying Routes Data without reading or writing from/to OSM-Wiki (GitHub)"

    if [ -d "$WORK_LOC" ]
    then
        if [ -n "$WIKI_ROUTES_PAGE" ]
        then
            if [ -f "$WORK_LOC/$ROUTES_FILE" ]
            then
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $WORK_LOC/$ROUTES_FILE)

                # put the code to modify the data here (sed, awk, perl, ... calls)

#                if [ "$COUNTRY_DIR" == "DE" -o "$COUNTRY_DIR" == "AT" ]
#                then
#                    awk 'BEGIN { print_em=0; }
#                            /^<pre>/ { print "Diese Seite entspricht dem PTNA-CSV-Format. Für weitere Informationen siehe [[DE:Public Transport Network Analysis/Syntax der CSV-Daten]].\n\n<pre>"; getline; print $0; getline; print $0; getline; print $0; next; }
#                            /^#/ { if ( print_em == 1 ) { print $0; } next; }
#                            /^.*/ { print_em = 1; print $0; }
#                        ' $WORK_LOC/$ROUTES_FILE > $WORK_LOC/$ROUTES_FILE.manipulated
#                elif [ "$COUNTRY_DIR" == "FR" ]
#                then
#                    awk 'BEGIN { print_em=0; }
#                            /^<pre>/ { print "Cette page respecte le format CSV de PTNA. Pour plus d%%%informations, voir [[FR:Public Transport Network Analysis/Syntaxe des données CSV]].\n\n<pre>"; getline; print $0; getline; print $0; getline; print $0; next; }
#                            /^#/ { if ( print_em == 1 ) { print $0; } next; }
#                            /^.*/ { print_em = 1; print $0; }
#                        ' $WORK_LOC/$ROUTES_FILE | sed -e "s/d%%%informations/d'informations/" > $WORK_LOC/$ROUTES_FILE.manipulated
#                else
#                    awk 'BEGIN { print_em=0; }
#                            /^<pre>/ { print "This page follows the PTNA CSV format. For more information, see [[Public Transport Network Analysis/Syntax of CSV data]].\n\n<pre>"; getline; print $0; getline; print $0; getline; print $0; next; }
#                            /^#/ { if ( print_em == 1 ) { print $0; } next; }
#                            /^.*/ { print_em = 1; print $0; }
#                        ' $WORK_LOC/$ROUTES_FILE > $WORK_LOC/$ROUTES_FILE.manipulated
#                fi
#
#                mv $WORK_LOC/$ROUTES_FILE.manipulated $WORK_LOC/$ROUTES_FILE
                # end of code here

                echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $WORK_LOC/$ROUTES_FILE)
            else
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "$WIKI_ROUTES_PAGE configured but does not yet exist"
            fi
        else
            if [ -f "$SETTINGS_DIR/$ROUTES_FILE" ]
            then
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'$ROUTES_FILE' provided by GitHub"
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $SETTINGS_DIR/$ROUTES_FILE)

                # put the code to modify the data here (sed, awk, perl, ... calls)

#                if [ "$COUNTRY_DIR" == "DE" -o "$COUNTRY_DIR" == "AT" ]
#                then
#                    awk 'BEGIN { print_em=0; }
#                            { if ( NR==1 ) { print "#\n# Diese Seite entspricht dem PTNA-CSV-Format. Für weitere Informationen siehe https://wiki.openstreetmap.org/wiki/DE:Public_Transport_Network_Analysis/Syntax_der_CSV-Daten\n#"; getline; print $0; getline; print $0; next; } }
#                            /^#/ { if ( print_em == 1 ) { print $0; } next; }
#                            /^.*/ { print_em = 1; print $0; }
#                        ' $WORK_LOC/$ROUTES_FILE > $WORK_LOC/$ROUTES_FILE.manipulated
#                elif [ "$COUNTRY_DIR" == "FR" ]
#                then
#                    awk 'BEGIN { print_em=0; }
#                            { if ( NR==1 ) { print "#\n# Cette page respecte le format CSV de PTNA. Pour plus d%%%informations, voir https://wiki.openstreetmap.org/wiki/FR:Public_Transport_Network_Analysis/Syntaxe_des_données_CSV\n#"; getline; print $0; getline; print $0; next; } }
#                            /^#/ { if ( print_em == 1 ) { print $0; } next; }
#                            /^.*/ { print_em = 1; print $0; }
#                        ' $WORK_LOC/$ROUTES_FILE | sed -e "s/d%%%informations/d'informations/" > $WORK_LOC/$ROUTES_FILE.manipulated
#                else
#                    awk 'BEGIN { print_em=0; }
#                            { if ( NR==1 ) { print "#\n# This page follows the PTNA CSV format. For more information, see https://wiki.openstreetmap.org/wiki/Public_Transport_Network_Analysis/Syntax_of_CSV_data\n#"; getline; print $0; getline; print $0; next; } }
#                            /^#/ { if ( print_em == 1 ) { print $0; } next; }
#                            /^.*/ { print_em = 1; print $0; }
#                        ' $WORK_LOC/$ROUTES_FILE > $WORK_LOC/$ROUTES_FILE.manipulated
#                fi
#
#                mv $WORK_LOC/$ROUTES_FILE.manipulated $WORK_LOC/$ROUTES_FILE
                # end of code here

                echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $SETTINGS_DIR/$ROUTES_FILE)
            else
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "no file: '$ROUTES_FILE'"
            fi
        fi
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Work dir $WORK_LOC does not exist/could not be created"
    fi

fi

#
#
#

if [ "$getroutes" = "true" -o "$getroutesraw" = "true" ]
then
    if [ -d "$WORK_LOC" ]
    then
        start=$(date --utc "+%s")

        if [ -n "$WIKI_ROUTES_PAGE" ]
        then
            # special handling of ' in a location name
            location="$(echo $WIKI_ROUTES_PAGE | sed -e 's/Kar.Ouest/Kar%27Ouest/')"


            if [ -f "$WORK_LOC/$ROUTES_FILE" ]
            then
                mv "$WORK_LOC/$ROUTES_FILE" "$WORK_LOC/$ROUTES_FILE.save"
            fi

            if [ "$getroutesraw" = "true" ]
            then
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Reading raw routes Wiki page '$WIKI_ROUTES_PAGE' to file '$WORK_LOC/$ROUTES_FILE'"
                log=$(ptna-wiki-page.pl --pull --page=$WIKI_ROUTES_PAGE --file=$WORK_LOC/$ROUTES_FILE 2>&1)
                ret=$?
            else
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Reading parsed routes Wiki page '$WIKI_ROUTES_PAGE' to file '$WORK_LOC/$ROUTES_FILE'"
                log=$(ptna-wiki-page.pl --parse --page=$WIKI_ROUTES_PAGE --file=$WORK_LOC/$ROUTES_FILE 2>&1)
                ret=$?
            fi
            echo $log | sed -e 's/ \([0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9] \)/\n\1/g'
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "ptna-wiki-page.pl returned $ret"
            if [ -f "$WORK_LOC/$ROUTES_FILE" ]
            then
                ROUTES_SIZE="$(stat -c '%s' $WORK_LOC/$ROUTES_FILE)"
                ROUTES_TIMESTAMP_UTC="$(echo $log | grep -F "timestamp =" | sed -e 's/.*timestamp\s*=\s*\(20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z\).*/\1/')"
                ROUTES_TIMESTAMP_LOC="$(date --date "$ROUTES_TIMESTAMP_UTC" '+%Y-%m-%d %H:%M:%S %Z' | sed -e 's/ \([+-][0-9]*\)$/ UTC\1/')"
                if [ $(grep -c '#REDIRECT *\[\[' $WORK_LOC/$ROUTES_FILE) -eq 0 ]
                then
                    modified="$(date --utc --date "$ROUTES_TIMESTAMP_UTC" '+%s')"
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $WORK_LOC/$ROUTES_FILE)
                else
                    ROUTES_SIZE=-2
                    modified=0
                    ret=99
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'$ROUTES_FILE' includes a '#REDIRECT'"
                fi
                rm -f "$WORK_LOC/$ROUTES_FILE.save"
            else
                if [ -f "$WORK_LOC/$ROUTES_FILE.save" ]
                then
                    mv "$WORK_LOC/$ROUTES_FILE.save" "$WORK_LOC/$ROUTES_FILE"
                    ROUTES_SIZE=-3
                    modified=0
                    ret=98
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Downloading '$ROUTES_FILE' failed, using previous one"
                else
                    ROUTES_SIZE=-1
                    modified=0
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Downloading '$ROUTES_FILE' failed"
                fi
            fi
        else
            location="$SETTINGS_DIR/$ROUTES_FILE"
            if [ -f "$SETTINGS_DIR/$ROUTES_FILE" ]
            then
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'$ROUTES_FILE' provided by GitHub, copy to $WORK_LOC"
                cp $SETTINGS_DIR/$ROUTES_FILE $WORK_LOC/$ROUTES_FILE
                ret=$?
                ROUTES_SIZE="$(stat -c '%s' $WORK_LOC/$ROUTES_FILE)"
                ROUTES_TIMESTAMP_UTC="$(stat -c '%y' $SETTINGS_DIR/$ROUTES_FILE)"
                ROUTES_TIMESTAMP_LOC="$(date --date "$ROUTES_TIMESTAMP_UTC" '+%Y-%m-%d %H:%M:%S %Z' | sed -e 's/ \([+-][0-9]*\)$/ UTC\1/')"
                modified="$(date --utc --date "$ROUTES_TIMESTAMP_UTC" '+%s')"
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $WORK_LOC/$ROUTES_FILE)
            else
                ROUTES_SIZE=0
                modified=0
                ret=0
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "no file: '$ROUTES_FILE'"
            fi
        fi
        stop=$(date --utc "+%s")
        ROUTES_RET="$ret"
        sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO routes (id,start,stop,ret,modified,location,size) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$ret,$modified,'$location',$ROUTES_SIZE);"
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Work dir $WORK_LOC does not exist/could not be created"
    fi
fi

#
#
#

if [ "$gettalk" = "true" ]
then
    if [ -d "$WORK_LOC" ]
    then
        if [ -n "$ANALYSIS_TALK" ]
        then
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Reading Analysis Talk Wiki page '$ANALYSIS_TALK' to file '$WORK_LOC/$TALK_FILE'"
            ptna-wiki-page.pl --pull --page=$ANALYSIS_TALK --file=$WORK_LOC/$TALK_FILE
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $WORK_LOC/$TALK_FILE)
        fi
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Work dir $WORK_LOC does not exist/could not be created"
    fi
fi

#
#
#

if [ "$analyze" = "true" ]
then
    echo $(date "+%Y-%m-%d %H:%M:%S %Z")  "Analyze $PREFIX"

    if [ -d "$WORK_LOC" ]
    then
        if [ -f $OSM_XML_FILE_ABSOLUTE ]
        then
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $OSM_XML_FILE_ABSOLUTE)

            if [ -s $OSM_XML_FILE_ABSOLUTE ]
            then
                rm -f $WORK_LOC/$DIFF_FILE.diff

                if [ -f "$WORK_LOC/$HTML_FILE" -a -s "$WORK_LOC/$HTML_FILE" ]
                then
                    mv $WORK_LOC/$HTML_FILE $WORK_LOC/$SAVE_FILE
                fi
                if [ -z "$WIKI_ROUTES_PAGE" ]
                then
                    OPTION_NOPRE='--nopre'          # CSV data from WIKI have <pre> ... </pre>, others have not
                fi
                start=$(date --utc "+%s")
                START_ANALYSIS=$(date --date @$start "+%Y-%m-%d %H:%M:%S %Z")
                ionice -c Idle nice -n 19 \
                ptna-routes.pl --v \
                               --title="$PREFIX" \
                               $ANALYSIS_OPTIONS \
                               --expect-network-short-as="$EXPECT_NETWORK_SHORT_AS" \
                               --expect-network-short-for="$EXPECT_NETWORK_SHORT_FOR" \
                               --expect-network-long-as="$EXPECT_NETWORK_LONG_AS" \
                               --expect-network-long-for="$EXPECT_NETWORK_LONG_FOR" \
                               --network-long-regex="$NETWORK_LONG" \
                               --network-short-regex="$NETWORK_SHORT" \
                               --operator-regex="$OPERATOR_REGEX" \
                               --routes-file=$WORK_LOC/$ROUTES_FILE \
                               --osm-xml-file=$OSM_XML_FILE_ABSOLUTE \
                               $OPTION_NOPRE \
                               2>&1 > $WORK_LOC/$HTML_FILE | tee $WORK_LOC/$HTML_FILE.log
                stop=$(date --utc "+%s")
                END_ANALYSIS=$(date --date @$stop "+%Y-%m-%d %H:%M:%S %Z")

                if [ -s "$WORK_LOC/$HTML_FILE" ]
                then
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Analysis succeeded, '$WORK_LOC/$HTML_FILE' created"
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $WORK_LOC/$HTML_FILE)

                    #if [ -f "$WORK_LOC/$SAVE_FILE" -a -s "$WORK_LOC/$SAVE_FILE" ]
                    #then
                    #    diff $WORK_LOC/$SAVE_FILE $WORK_LOC/$HTML_FILE > $WORK_LOC/$DIFF_FILE
                    #    DIFF_SIZE=$(stat -c '%s' $WORK_LOC/$DIFF_FILE)
                    #    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Diff size:  $DIFF_SIZE $WORK_LOC/$DIFF_FILE"
                    #    DIFF_LINES=$(grep '^[<>]' $WORK_LOC/$DIFF_FILE | grep -E -v -c '(OSM-Base|Areas) Time')
                    #    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Diff lines: $DIFF_LINES $WORK_LOC/$DIFF_FILE"
                    #else
                        rm -f $WORK_LOC/$SAVE_FILE
                    #fi

                    ERROR_MISSING_DATA=$(grep -F ' Error in input data (positive): insufficient data for' $WORK_LOC/$HTML_FILE.log | sed  -e 's/^.* : \s*//' -e 's/ /\n/g' | sort -u | wc -l)

                    if [ -n "$PTNA_EXTRACT_GETIDS" ]
                    then
                        # This is related to ptna issue #164 "Improve handling of missing/insufficient data when using planet extracts"
                        # First Step: collecting IDs of OSM object where data is missing

                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Checking for 'Error in input data (positive): insufficient data for ...' in log file: $WORK_LOC/$HTML_FILE.log"

                        # ensure, file exists
                        touch $WORK_LOC/$PREFIX-osmium-getid-id-file.txt
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Handling current ID input data for 'osmium getid ...'"
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Lines: " $(wc -l $WORK_LOC/$PREFIX-osmium-getid-id-file.txt)

                        cat $WORK_LOC/$PREFIX-osmium-getid-id-file.txt > $WORK_LOC/$PREFIX-tmp-getidlist.txt
                        cat $WORK_LOC/$PREFIX-osmium-getid-id-file.txt > $WORK_LOC/$PREFIX-osmium-getid-id-file-old.txt

                        grep -F 'Error in input data (positive): insufficient data for' $WORK_LOC/$HTML_FILE.log | \
                        sed  -e 's/^.* : \s*//' -e 's/ /\n/g' >> $WORK_LOC/$PREFIX-tmp-getidlist.txt

                        sort -u $WORK_LOC/$PREFIX-tmp-getidlist.txt > $WORK_LOC/$PREFIX-osmium-getid-id-file.txt

                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Created new ID input data for 'osmium getid ...'"
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Lines: " $(wc -l $WORK_LOC/$PREFIX-osmium-getid-id-file.txt)
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Diff between old and new ID input data for 'osmium getid ...'"
                        diff $WORK_LOC/$PREFIX-osmium-getid-id-file-old.txt $WORK_LOC/$PREFIX-osmium-getid-id-file.txt
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "End diff ..."

                        rm -f $WORK_LOC/$PREFIX-tmp-getidlist.txt $WORK_LOC/$PREFIX-osmium-getid-id-file-old.txt
                    fi
                else
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'$WORK_LOC/$HTML_FILE' is empty"
                    ret_code=10
                fi
                size="$(stat -c '%s' $WORK_LOC/$HTML_FILE)"
                sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO analysis (id,start,stop,size) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,$size);"
            else
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'$OSM_XML_FILE_ABSOLUTE' is empty"
                ret_code=11
                if [ -f "$WORK_LOC/$HTML_FILE" ]
                then
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $WORK_LOC/$HTML_FILE)
                fi
            fi
        else
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'$OSM_XML_FILE_ABSOLUTE' does not exist"
        fi
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Work dir $WORK_LOC does not exist/could not be created"
    fi
fi

#
#
#

if [ "$updateresult" = "true" ]
then
    if [ -d "$WORK_LOC" ]
    then
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Creating analysis details file '$WORK_LOC/$DETAILS_FILE'"

        RESULTS_LOC="$PTNA_TARGET_LOC/$PTNA_RESULTS_LOC/$SUB_DIR"
        OVERPASS_SEARCH_AREA=$(echo $OVERPASS_QUERY | \
                               sed -e 's/^.*interpreter?data=//' \
                                   -e 's/^\[timeout:[0-9]*\];//' \
                                   -e 's/^(rel(//'               \
                                   -e 's/;(.*$//'                \
                                   -e 's/)\[~.*$//')
        lang=$(echo $ANALYSIS_OPTIONS | sed -e 's/^.*--language=\([a-z_][a-z_][A-Za-z_]*\)\s.*$/\1/' | grep '^[a-z_][a-z_][A-Za-z_]*$')


        echo "REGION_NAME=$PTNA_WWW_REGION_NAME"                            >  $WORK_LOC/$DETAILS_FILE
        echo "REGION_LINK=$PTNA_WWW_REGION_LINK"                            >> $WORK_LOC/$DETAILS_FILE
        echo "NETWORK_NAME=$PTNA_WWW_NETWORK_NAME"                          >> $WORK_LOC/$DETAILS_FILE
        echo "NETWORK_LINK=$PTNA_WWW_NETWORK_LINK"                          >> $WORK_LOC/$DETAILS_FILE
        echo "DISCUSSION_NAME=$PTNA_WWW_DISCUSSION_NAME"                    >> $WORK_LOC/$DETAILS_FILE
        echo "DISCUSSION_LINK=$PTNA_WWW_DISCUSSION_LINK"                    >> $WORK_LOC/$DETAILS_FILE
        echo "ROUTES_NAME=$PTNA_WWW_ROUTES_NAME"                            >> $WORK_LOC/$DETAILS_FILE
        echo "ROUTES_LINK=$PTNA_WWW_ROUTES_LINK"                            >> $WORK_LOC/$DETAILS_FILE
        echo "ROUTES_SIZE=$ROUTES_SIZE"                                     >> $WORK_LOC/$DETAILS_FILE
        echo "ROUTES_TIMESTAMP_UTC=$ROUTES_TIMESTAMP_UTC"                   >> $WORK_LOC/$DETAILS_FILE
        echo "ROUTES_TIMESTAMP_LOC=$ROUTES_TIMESTAMP_LOC"                   >> $WORK_LOC/$DETAILS_FILE
        echo "ROUTES_RET=$ROUTES_RET"                                       >> $WORK_LOC/$DETAILS_FILE
        echo "TZ=${PTNA_TIMEZONE}"                                          >> $WORK_LOC/$DETAILS_FILE
        echo "TZSHORT=$(TZ=${PTNA_TIMEZONE:=Europe/Berlin} date '+%Z')"     >> $WORK_LOC/$DETAILS_FILE
        echo "UTC=UTC$(TZ=${PTNA_TIMEZONE:=Europe/Berlin} date '+%:::z')"   >> $WORK_LOC/$DETAILS_FILE
        echo "OVERPASS_QUERY=$OVERPASS_QUERY"                               >> $WORK_LOC/$DETAILS_FILE
        echo "OVERPASS_SEARCH_AREA=$OVERPASS_SEARCH_AREA"                   >> $WORK_LOC/$DETAILS_FILE
        echo "CALL_PARAMS=$CALL_PARAMS"                                     >> $WORK_LOC/$DETAILS_FILE
        echo "START_DOWNLOAD=$START_DOWNLOAD"                               >> $WORK_LOC/$DETAILS_FILE
        echo "END_DOWNLOAD=$END_DOWNLOAD"                                   >> $WORK_LOC/$DETAILS_FILE
        echo "DOWNLOAD_TRIES=$DOWNLOAD_TRIES"                               >> $WORK_LOC/$DETAILS_FILE
        if [ -f $OSM_XML_FILE_ABSOLUTE ]
        then
            echo "OSM_BASE=$OSM_BASE"                                                                          >> $WORK_LOC/$DETAILS_FILE
            echo "OSM_XML_FILE=$OSM_XML_FILE_ABSOLUTE"                                                         >> $WORK_LOC/$DETAILS_FILE
            echo "OSM_XML_FILE_SIZE=$(ls -s --format=single-column $OSM_XML_FILE_ABSOLUTE | awk '{print $1}')" >> $WORK_LOC/$DETAILS_FILE
            echo "OSM_XML_FILE_SIZE_BYTE=$(stat -c '%s' $OSM_XML_FILE_ABSOLUTE)"                               >> $WORK_LOC/$DETAILS_FILE
        fi
        if [ -n "$PTNA_EXTRACT_SOURCE" ]
        then
            BASENAME=$(basename ${PTNA_EXTRACT_SOURCE/.osm.*})
            echo $(date "+%Y-%m-%d %H:%M:%S %Z")  "Searching area file for 'osmium extract': find $PTNA_NETWORKS_LOC -type f -wholename $BASENAME.geojson -o -wholename $BASENAME.poly"
            EXTRACT_SEARCH_AREA=$(find $PTNA_NETWORKS_LOC -type f -name "$BASENAME.geojson" -o -name "$BASENAME.poly")
            if [ -n "$PTNA_EXTRACT_GETIDS" ]
            then
                echo $(date "+%Y-%m-%d %H:%M:%S %Z")  "Searching input file for 'osmium getid': find $PTNA_NETWORKS_LOC -type f -name $PTNA_EXTRACT_GETIDS.geojson -o -name $PTNA_EXTRACT_GETIDS.poly"
                EXTRACT_GETID_AREA=$(find $(dirname $PTNA_NETWORKS_LOC) -type f -name "$PTNA_EXTRACT_GETIDS.geojson" -o -name "$PTNA_EXTRACT_GETIDS.poly")
            fi

            echo "START_FILTER=$START_FILTER"                                                                  >> $WORK_LOC/$DETAILS_FILE
            echo "ERROR_GETID_NOTFOUND=$ERROR_GETID_NOTFOUND"                                                  >> $WORK_LOC/$DETAILS_FILE
            echo "END_FILTER=$END_FILTER"                                                                      >> $WORK_LOC/$DETAILS_FILE
            echo "EXTRACT_FILE=$WORK_LOC/$PTNA_EXTRACT_SOURCE"                                                 >> $WORK_LOC/$DETAILS_FILE
            echo "EXTRACT_SIZE_BYTE=$EXTRACT_SIZE"                                                             >> $WORK_LOC/$DETAILS_FILE
            echo "EXTRACT_SEARCH_AREA=$EXTRACT_SEARCH_AREA"                                                    >> $WORK_LOC/$DETAILS_FILE
            echo "EXTRACT_GETID_AREA=$EXTRACT_GETID_AREA"                                                      >> $WORK_LOC/$DETAILS_FILE
        fi
        echo "START_ANALYSIS=$START_ANALYSIS"            >> $WORK_LOC/$DETAILS_FILE
        echo "ERROR_MISSING_DATA=$ERROR_MISSING_DATA"    >> $WORK_LOC/$DETAILS_FILE
        echo "END_ANALYSIS=$END_ANALYSIS"                >> $WORK_LOC/$DETAILS_FILE
        echo "analysis-options=$ANALYSIS_OPTIONS"        >> $WORK_LOC/$DETAILS_FILE
        echo "lang=$lang"                                >> $WORK_LOC/$DETAILS_FILE
        echo "expect-network-short-as=$EXPECT_NETWORK_SHORT_AS"    >> $WORK_LOC/$DETAILS_FILE
        echo "expect-network-short-for=$EXPECT_NETWORK_SHORT_FOR"  >> $WORK_LOC/$DETAILS_FILE
        echo "expect-network-long-as=$EXPECT_NETWORK_LONG_AS"      >> $WORK_LOC/$DETAILS_FILE
        echo "expect-network-long-for=$EXPECT_NETWORK_LONG_FOR"    >> $WORK_LOC/$DETAILS_FILE
        echo "network-long-regex=$NETWORK_LONG"          >> $WORK_LOC/$DETAILS_FILE
        echo "network-short-regex=$NETWORK_SHORT"        >> $WORK_LOC/$DETAILS_FILE
        echo "operator-regex=$OPERATOR_REGEX"            >> $WORK_LOC/$DETAILS_FILE

        echo $(date "+%Y-%m-%d %H:%M:%S %Z")  "Updating '$WORK_LOC/$HTML_FILE' to '$RESULTS_LOC'"

        if [ -f $WORK_LOC/$HTML_FILE ]
        then
            #if [ -s $WORK_LOC/$HTML_FILE ]
            #then
                NEW_OSM_Base_Time="$(awk '/OSM-Base Time : .* UTC/ { print $4 "T" $5 "Z"; exit; }' $WORK_LOC/$HTML_FILE)"
                NEW_Local_OSM_Base_Time="$(TZ=${PTNA_TIMEZONE:=Europe/Berlin} date --date "$NEW_OSM_Base_Time" '+%Y-%m-%d %H:%M:%S %Z' | sed -e 's/ \([+-][0-9]*\)$/ UTC\1/')"

                echo "NEW_DATE_UTC=$NEW_OSM_Base_Time"       >> $WORK_LOC/$DETAILS_FILE
                echo "NEW_DATE_LOC=$NEW_Local_OSM_Base_Time" >> $WORK_LOC/$DETAILS_FILE

                if [ ! -d "$RESULTS_LOC" ]
                then
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Creating directory $RESULTS_LOC"
                    mkdir -p $RESULTS_LOC
                fi

                if [ -d "$RESULTS_LOC" ]
                then
                    start=$(date --utc "+%s")
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z")  "Copying '$RESULTS_LOC/$HTML_FILE' to '$WORK_LOC/$SAVE_FILE'"
                    if [ -f $RESULTS_LOC/$HTML_FILE ]
                    then
                        cp $RESULTS_LOC/$HTML_FILE $WORK_LOC/$SAVE_FILE
                    else
                        # if there is no *.html file on the Web server side, the we delete also the local *.save file, so that a copy will take place
                        rm -f $WORK_LOC/$SAVE_FILE
                    fi

                    HAS_RELEVANT_DIFF=true
                    if [ -f "$WORK_LOC/$SAVE_FILE" ]
                    then
                        OLD_OSM_Base_Time="$(awk '/OSM-Base Time : .* UTC/ { print $4 "T" $5 "Z"; exit; }' $WORK_LOC/$SAVE_FILE)"
                        OLD_Local_OSM_Base_Time="$(TZ=${PTNA_TIMEZONE:=Europe/Berlin} date --date "$OLD_OSM_Base_Time" '+%Y-%m-%d %H:%M:%S %Z' | sed -e 's/ \([+-][0-9]*\)$/ UTC\1/')"

                        diff $WORK_LOC/$SAVE_FILE $WORK_LOC/$HTML_FILE > $WORK_LOC/$DIFF_FILE

                        DIFF_SIZE=$(stat -c '%s' $WORK_LOC/$DIFF_FILE)
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Diff size:  $DIFF_SIZE $WORK_LOC/$DIFF_FILE"
                        DIFF_LINES=$(grep '^[<>]' $WORK_LOC/$DIFF_FILE | grep -E -v -c '(OSM-Base|Areas) Time')
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Diff lines: $DIFF_LINES $WORK_LOC/$DIFF_FILE"
                        if [ $DIFF_LINES -eq 0 ]
                        then
                            HAS_RELEVANT_DIFF=false
                        fi
                    else
                        DIFF_LINES=$(wc -l $WORK_LOC/$HTML_FILE | sed -e 's/ .*$//')
                    fi

                    if [ "$HAS_RELEVANT_DIFF" == "true" ]
                    then
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z")  "Copying '$WORK_LOC/$HTML_FILE' to '$RESULTS_LOC'"
                        cp $WORK_LOC/$HTML_FILE $RESULTS_LOC

                        if [ -n "$(which htmldiff.pl)" ]
                        then
                            if [ -f "$WORK_LOC/$SAVE_FILE" ]
                            then
                                timeout 900 htmldiff.pl -c $WORK_LOC/$SAVE_FILE $WORK_LOC/$HTML_FILE > $WORK_LOC/$DIFF_HTML_FILE
                                ret_code=$?
                                if [ $ret_code -eq 124 ]
                                then
                                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "htmldiff.pl:  killed after 900 seconds"
                                    HTML_DIFF=99999999
                                    rm -f $WORK_LOC/$DIFF_HTML_FILE
                                else
                                    HTML_DIFF=$(grep -F -c 'class="diff-' $WORK_LOC/$DIFF_HTML_FILE)
                                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "HTML diff:  '$HTML_DIFF'"
                                    echo "HTML_DIFF=$HTML_DIFF" >> $WORK_LOC/$DETAILS_FILE
                                fi
                            else
                                timeout 900 htmldiff.pl -c $WORK_LOC/$HTML_FILE $WORK_LOC/$HTML_FILE > $WORK_LOC/$DIFF_HTML_FILE
                                if [ $ret_code -eq 124 ]
                                then
                                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "htmldiff.pl:  killed after 900 seconds"
                                    HTML_DIFF=99999999
                                    rm -f $WORK_LOC/$DIFF_HTML_FILE
                                else
                                    HTML_DIFF=$DIFF_LINES
                                fi
                            fi

                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Copying '$WORK_LOC/$DIFF_HTML_FILE' to '$RESULTS_LOC'"
                            cp $WORK_LOC/$DIFF_HTML_FILE $RESULTS_LOC

                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Updating analysis details file '$WORK_LOC/$DETAILS_FILE' old date = new"
                            echo "OLD_DATE_UTC=$NEW_OSM_Base_Time"       >> $WORK_LOC/$DETAILS_FILE
                            echo "OLD_DATE_LOC=$NEW_Local_OSM_Base_Time" >> $WORK_LOC/$DETAILS_FILE
                            echo "OLD_OR_NEW=new"                        >> $WORK_LOC/$DETAILS_FILE
                        else
                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "no htmldiff.pl tool: no HTML-Diff Analysis page '$HTMLDIFF_FILE'"
                            HTML_DIFF=0

                            echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Updating analysis details file '$WORK_LOC/$DETAILS_FILE' old date = empty"
                            echo "OLD_DATE_UTC="  >> $WORK_LOC/$DETAILS_FILE
                            echo "OLD_DATE_LOC="  >> $WORK_LOC/$DETAILS_FILE
                            echo "OLD_OR_NEW=old" >> $WORK_LOC/$DETAILS_FILE
                        fi
                        stop=$(date --utc "+%s")
                        sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO updateresult (id,start,stop,updated,diff_lines,html_changes) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,1,$DIFF_LINES,$HTML_DIFF);"
                    else
                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "No relevant changes on '$HTML_FILE'"

                        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Updating analysis details file '$WORK_LOC/$DETAILS_FILE' old date = old"
                        echo "OLD_DATE_UTC=$OLD_OSM_Base_Time"       >> $WORK_LOC/$DETAILS_FILE
                        echo "OLD_DATE_LOC=$OLD_Local_OSM_Base_Time" >> $WORK_LOC/$DETAILS_FILE
                        echo "OLD_OR_NEW=old"                        >> $WORK_LOC/$DETAILS_FILE
                        stop=$(date --utc "+%s")
                        sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "INSERT INTO updateresult (id,start,stop,updated,diff_lines,html_changes) VALUES ($PTNA_NETWORK_DB_ID,$start,$stop,0,0,0);"
                    fi

                    # mark all finished analysis runs in analysis queue for this network as 'outdated'

                    if [ -f $ANALYSIS_QUEUE ]
                    then
                        sqlite3 $SQ_OPTIONS $ANALYSIS_QUEUE "UPDATE queue SET status='outdated' WHERE network='$PREFIX' AND status='finished';"
                    fi

                else
                    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Target location $RESULTS_LOC does not exist/could not be created"
                fi
            #else
            #    echo $(date "+%Y-%m-%d %H:%M:%S %Z") $WORK_LOC/$HTML_FILE is empty
            #    echo $(date "+%Y-%m-%d %H:%M:%S %Z") $(ls -l $WORK_LOC/$HTML_FILE)
            #fi
        else
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") $WORK_LOC/$HTML_FILE does not exist
        fi
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Work dir $WORK_LOC does not exist/could not be created"
    fi
fi

#
#
#

if [ "$pushroutes" = "true" ]
then
    if [ -f $WORK_LOC/$ROUTES_FILE ]
    then
        if [ -s $WORK_LOC/$ROUTES_FILE ]
        then
            if [ -n "$WIKI_ROUTES_PAGE" ]
            then
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Writing Routes file '$WORK_LOC/$ROUTES_FILE' to Wiki page '$WIKI_ROUTES_PAGE'"
                ptna-wiki-page.pl --push --page=$WIKI_ROUTES_PAGE --file=$WORK_LOC/$ROUTES_FILE --summary="Documentation of syntax of this file moved to OSM-Wiki"
                sleep 10   # to avoid being blocked by rate limit of wiki
            else
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'$ROUTES_FILE' provided by GitHub, copy from $WORK_LOC"
                cp $WORK_LOC/$ROUTES_FILE $SETTINGS_DIR/$ROUTES_FILE
            fi
        else
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") $WORK_LOC/$ROUTES_FILE is empty
        fi
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") $WORK_LOC/$ROUTES_FILE does not exist
    fi
fi

#
#
#

if [ "$pushtalk" = "true" ]
then
    if [ -n "$ANALYSIS_TALK" ]
    then
        if [ -f $WORK_LOC/$TALK_FILE ]
        then
            if [ -s $WORK_LOC/$TALK_FILE ]
            then
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Writing Analysis Talk file '$WORK_LOC/$TALK_FILE' to Wiki page '$ANALYSIS_TALK'"
                ptna-wiki-page.pl --push --page=$ANALYSIS_TALK --file=$WORK_LOC/$TALK_FILE --summary="update by PTNA"
            else
                echo $(date "+%Y-%m-%d %H:%M:%S %Z") $WORK_LOC/$TALK_FILE is empty
            fi
        else
            echo $(date "+%Y-%m-%d %H:%M:%S %Z") $WORK_LOC/$TALK_FILE does not exist
        fi
    fi
fi

#
#
#

if [ "$watchroutes" = "true" ]
then
    if [ -n "$WIKI_ROUTES_PAGE" ]
    then
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Setting 'watch' on Wiki page '$WIKI_ROUTES_PAGE'"
        ptna-wiki-page.pl --watch --page=$WIKI_ROUTES_PAGE
    else
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "'$ROUTES_FILE' provided by GitHub"
    fi
fi

#
#
#

if [ "$watchtalk" = "true" ]
then
    if [ -n "$ANALYSIS_TALK" ]
    then
        echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Setting 'watch' on Wiki page '$ANALYSIS_TALK'"
        ptna-wiki-page.pl --watch --page=$ANALYSIS_TALK
    fi
fi

if [ -d "$WORK_LOC" ]
then
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Handling Statistics DB $WORK_LOC/$STATISTICS_DB"

    sqlite3 $SQ_OPTIONS $WORK_LOC/$STATISTICS_DB "UPDATE ptna SET stop=$(date --utc '+%s') WHERE id=$PTNA_NETWORK_DB_ID;"

else
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Work dir $WORK_LOC does not exist/could not be created"
fi

if [ -d "$EXECUTION_MUTEX" ]
then
    LOCKED_AT=$(stat -c "%w" $EXECUTION_MUTEX)
    echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Release MUTEX $EXECUTION_MUTEX, has been locked at $LOCKED_AT"
    rmdir $EXECUTION_MUTEX
fi

echo $(date "+%Y-%m-%d %H:%M:%S %Z") "Analysis exits with: $ret_code"

exit $ret_code
