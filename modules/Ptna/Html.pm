package Ptna::Html;

use strict;
use warnings;

use Exporter;
use base qw (Exporter);

our @EXPORT_OK = qw( html_escape handle_foreign );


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

1;
