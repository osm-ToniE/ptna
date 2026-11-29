package Ptna::OsmRef;

use strict;
use warnings;

use Locale::gettext qw();       # 'gettext()' is overwritten in this file, so don't import it
use Encode;
use URI::Escape qw( uri_escape_utf8 );
use OSM::Data qw( %NODES %WAYS %RELATIONS );
use Ptna::Html qw( html_escape handle_foreign );

# language of the PTNA pages, used for the link to the PTNA map, set by the main program
our $LANGUAGE = undef;


#############################################################################################
#
# constructor: reference to an OSM object, new( $type, $id [, $tags] )
# $type is 'node', 'way' or 'relation', $tags is a ';' separated list of tags, the value of
# the first of them which is set is shown in front of the id.
#
# The data of the object is looked up now, so the result does not depend on later changes of
# the data when the text is rendered by to_string().
#
#############################################################################################

sub new {
    my ( $class, $type, $id, $tags ) = @_;

    my $self = bless { 'type' => $type // '', 'id' => $id, 'info' => '' }, $class;

    if ( $id ) {
        my $object = $self->_object();
        if ( $object ) {
            if ( $tags && $object->{'tag'} ) {
                foreach my $tag ( split( ';', $tags ) ) {
                    my $value = $object->{'tag'}->{$tag};
                    if ( defined($value) && $value ne '' ) {
                        $self->{'info'} = $value;
                        last;
                    }
                }
            }
            if ( $type eq 'relation' ) {
                foreach my $key ( 'relatify_relation', 'show_relation', 'unroll_relation', 'GTFS-HTML-TAG' ) {
                    $self->{$key} = $object->{$key};
                }
            }
        }
    }

    return $self;
}

sub _object {
    my $self = shift;

    return $NODES{$self->{'id'}}        if ( $self->{'type'} eq 'node' );
    return $WAYS{$self->{'id'}}         if ( $self->{'type'} eq 'way' );
    return $RELATIONS{$self->{'id'}}    if ( $self->{'type'} eq 'relation' );
    return;
}


#############################################################################################
#
# id(): the OSM id of the object
#
#############################################################################################

sub id {
    my $self = shift;

    return $self->{'id'};
}


#############################################################################################
#
# key(): a string which identifies the object, independent of language and tags
#
#############################################################################################

sub key {
    my $self = shift;

    return join ':', $self->{'type'}, $self->{'id'} // '';
}


#############################################################################################
#
# returns the HTML for the object: its type as icon, the info string and links to show or
# edit it (only for objects which already exist in OSM, i.e. with a positive id)
#
#############################################################################################

sub to_string {
    my $self = shift;

    my $type = $self->{'type'};
    my $id   = $self->{'id'};

    return ''   unless ( $id );
    return $id  unless ( $type eq 'node' || $type eq 'way' || $type eq 'relation' );

    my $info_string = $self->{'info'} ne '' ? sprintf( "'%s' ", handle_foreign( $self->{'info'} ) ) : '';
    my $image_url   = sprintf( '<img src="/img/%s.svg" alt="%s" />', ucfirst($type), ucfirst($type) );
    my $gtfs_tag    = $self->{'GTFS-HTML-TAG'};

    if ( $id > 0 ) {
        my $members   = $type eq 'relation' ? '&amp;relation_members=true' : '';
        my $type_url  = sprintf( '<a href="https://osm.org/%s/%s" title="%s">%s</a>', $type, $id, html_escape(gettext("Browse on map")), $id );
        my $id_url    = sprintf( '<a href="https://osm.org/edit?editor=id&amp;%s=%s" title="%s">iD</a>', $type, $id, html_escape(gettext("Edit in iD")) );
        my $josm_url  = sprintf( '<a href="http://127.0.0.1:8111/load_object?new_layer=false%s&amp;objects=%s%s" target="hiddenIframe" title="%s">JOSM</a>', $members, substr($type,0,1), $id, html_escape(gettext("Edit in JOSM")) );
        my @links     = ( $id_url, $josm_url );

        if ( $type eq 'relation' ) {
            if ( $self->{'relatify_relation'} ) {
                push @links, sprintf( '<a href="https://relatify.monicz.dev/?relation=%s&load=1" target="blank" title="%s">Relatify</a>', $id, html_escape(gettext("Edit in Relatify")) );
            }
            if ( $self->{'show_relation'} ) {
                my $langparam = $LANGUAGE ? '&lang=' . uri_escape_utf8($LANGUAGE) : '';
                push @links, sprintf( '<a href="/relation.php?id=%d%s" title="%s">PTNA</a>', $id, $langparam, html_escape(gettext("Show relation on special map")) );
            }
            if ( $self->{'unroll_relation'} ) {
                push @links, sprintf( '<a href="https://jungle-bus.github.io/unroll/route.html?qa=yes&line=%d" title="%s">UNROLL</a>', $id, html_escape(gettext("Show route details on jungle-bus' unroll page")) );
            }
            push @links, $gtfs_tag  if ( $gtfs_tag );
        }

        return sprintf( '%s %s%s <small>(%s)</small>', $image_url, $info_string, $type_url, join( ', ', @links ) );
    }

    my $val = sprintf( '%s %s%s', $image_url, $info_string, $id );
    $val .= sprintf( ' <small>(%s)</small>', $gtfs_tag )    if ( $type eq 'relation' && $gtfs_tag );

    return $val;
}


#############################################################################################
#
# overwrite Locale::gettext::gettext() by our own function which simply decodes the retrieved data
#
#############################################################################################

sub gettext {
    return decode( 'utf8', Locale::gettext::gettext( @_ ) );
}

1;
