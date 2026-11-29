package Ptna::Html;

use strict;
use warnings;

use Exporter;
use base qw (Exporter);

use Locale::gettext qw();       # 'gettext()' is overwritten in this file, so don't import it
use Encode;
use URI::Escape qw( uri_escape_utf8 );

our @EXPORT_OK = qw( html_escape handle_foreign inject_data_link );


#############################################################################################
#
# escape the characters which have a special meaning in HTML
#
#############################################################################################

sub html_escape {
    my $text = shift;
    if ( $text ) {
        $text =~ s/&/&amp;/g;
        $text =~ s/</&lt;/g;
        $text =~ s/>/&gt;/g;
        $text =~ s/"/&quot;/g;
        $text =~ s/'/&#039;/g;
    }
    return $text;
}


#############################################################################################
#
# mark text taken from the data (which might be in any language and direction) as foreign
#
#############################################################################################

sub handle_foreign {
    my $text = shift;
    return '<span class="foreign" dir="auto">' . html_escape( $text ) . '</span>';
}


#############################################################################################
#
# returns a link which injects the given 'key=value' tags into a relation using JOSM
#
#############################################################################################

sub inject_data_link {
    my ( $relation_id, @key_and_value_list ) = @_;

    return ''   unless ( $relation_id && scalar(@key_and_value_list) > 0 );

    my $link_title = sprintf( "%s\n", gettext("Inject") );
    my $uri_params = '&addtags=' . join( uri_escape_utf8('|'), map { uri_escape_utf8($_) } @key_and_value_list );

    foreach my $kv ( @key_and_value_list ) {
        ( my $shown = $kv ) =~ s/=/' = '/;
        $link_title .= sprintf( "- '%s'\n", $shown );
    }
    $link_title .= sprintf( gettext( "into relation %s using JOSM" ), $relation_id );

    return ' <a href="http://127.0.0.1:8111/load_object?new_layer=false&relation_members=true&objects=r'
         . $relation_id
         . $uri_params
         . '" target="hiddenIframe" title="'
         . html_escape($link_title)
         . '"><img src="/img/Inject32.png" alt="'
         . html_escape(gettext("Inject data using JOSM"))
         . '" height="18" width="18" /></a>';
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
