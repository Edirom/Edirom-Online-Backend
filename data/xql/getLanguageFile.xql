xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns a language file as JSON or XML.
 :
 : The UI language is determined via eutil:getSetLanguage(). In JSON mode the keys of the
 : core language file and of the edition-specific (project) language file are merged into
 : one map; project entries take precedence. Otherwise the core language file is returned as XML.
 :
 : Request parameters:
 : - mode: 'json' for a JSON response, any other value for XML
 : - edition: URI of the Edition whose project language file is merged in (JSON mode)
 :
 : @return The language file as XML, or a JSON object with the fields lang, version and keys
 : @author <a href="mailto:roewenstrunk@edirom.de">Daniel Röwenstrunk</a>
 :)

(: IMPORTS ================================================================= :)

import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace response = "http://exist-db.org/xquery/response";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:media-type "application/xml";
declare option output:method "xml";
declare option output:indent "yes";

(: QUERY BODY ============================================================== :)

let $lang := eutil:getSetLanguage(())
let $mode := request:get-parameter('mode', '')
let $edition := request:get-parameter('edition', '')
let $file := $eutil:langDoc($lang)
let $projectFile := eutil:getDoc(edition:getLanguageFileURI($edition, $lang))

return
    if ($mode = 'json') then (
        let $serializationParameters := "method=text media-type=application/json encoding=utf-8"
        let $outputOptions :=
            <output:serialization-parameters>
                <output:method>json</output:method>
            </output:serialization-parameters>
        let $data := 
            map {
                "lang": $lang,
                "version": $file/langFile/version => normalize-space(),
                "keys": map:merge((
                    $file//entry ! map:entry(./string(@key), ./string(@value)),
                    $projectFile//entry ! map:entry(./string(@key), ./string(@value))
                ))
            }
        return
            response:stream($data => serialize($outputOptions), $serializationParameters)
    ) else
        ($file)